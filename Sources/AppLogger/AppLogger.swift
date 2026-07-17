import Foundation
#if canImport(os)
import os
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Internal runtime: holds the configured transport + subsystem and does the actual
/// emit work (console via os.Logger + hand-off to the remote transport).
enum LoggerRuntime {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _transport: RemoteLogTransport?
    nonisolated(unsafe) private static var _subsystem = Bundle.main.bundleIdentifier ?? "AppLogger"
    nonisolated(unsafe) private static var _user: String?
    nonisolated(unsafe) private static var _captureScreenshots = false
    nonisolated(unsafe) private static var lifecycleInstalled = false

    static func configure(transport: RemoteLogTransport, subsystem: String?, captureScreenshots: Bool) {
        lock.lock()
        _transport = transport
        if let subsystem { _subsystem = subsystem }
        _captureScreenshots = captureScreenshots
        lock.unlock()
        installLifecycleFlush()
    }

    static var transport: RemoteLogTransport? {
        lock.lock(); defer { lock.unlock() }; return _transport
    }
    static var subsystem: String {
        lock.lock(); defer { lock.unlock() }; return _subsystem
    }

    static var user: String? {
        lock.lock(); defer { lock.unlock() }; return _user
    }

    static var captureScreenshots: Bool {
        lock.lock(); defer { lock.unlock() }; return _captureScreenshots
    }

    static func setUser(_ id: String?) {
        lock.lock(); _user = id; lock.unlock()
    }

    static func flush() async {
        await transport?.flush()
    }

    // MARK: emit

    static func emit(
        level: LogLevel, category: String, message: String,
        fields: [String: JSONValue]?, file: String, function: String, line: Int,
        consoleLevel: LogLevel? = nil
    ) {
        #if canImport(os)
        // Console severity can differ from the remote one (e.g. show 5xx as .fault =
        // red in Xcode while keeping the remote level as .error for panel filtering).
        Logger(subsystem: subsystem, category: category)
            .log(level: (consoleLevel ?? level).osType, "\(message, privacy: .public)")
        #endif

        let event = LogEvent(
            level: level, category: category, message: message,
            context: context(file, function, line), fields: fields, client_ts: now(),
            user: user
        )
        guard let t = transport else { return }

        #if canImport(UIKit)
        // On error/fault (opt-in), grab a screenshot, upload it, and attach the URL.
        if captureScreenshots, level == .error || level == .fault {
            Task { @MainActor in
                let shot = ScreenshotCapture.jpeg()
                var ev = event
                if let shot, let url = await t.uploadScreenshot(shot) {
                    var f = ev.fields ?? [:]
                    f["screenshot_url"] = .string(url)
                    ev.fields = f
                }
                await t.enqueue(ev)
            }
            return
        }
        #endif

        Task { await t.enqueue(event) }
    }

    /// Large content: chunk on the console (os.Logger truncates ~1 KB dynamic text),
    /// but send the whole thing remotely.
    static func emitPayload(
        category: String, title: String, content: String, level: LogLevel,
        file: String, function: String, line: Int
    ) {
        chunkedConsole(category: category, title: title, content: content, level: level)

        let event = LogEvent(
            level: level, category: category, message: title,
            context: context(file, function, line),
            fields: ["title": .string(title), "content": .string(content)],
            client_ts: now(),
            user: user
        )
        if let t = transport { Task { await t.enqueue(event) } }
    }

    /// Console-only (Xcode) chunked output. Never sent remotely — for dev-time
    /// inspection when the remote copy already carries the data (e.g. in `fields`).
    static func emitConsole(category: String, title: String, content: String, level: LogLevel) {
        chunkedConsole(category: category, title: title, content: content, level: level)
    }

    // MARK: helpers

    /// Prints `title` then `content` to os.Logger, splitting content into numbered
    /// ~800-char chunks so nothing is truncated by unified logging.
    private static func chunkedConsole(category: String, title: String, content: String, level: LogLevel) {
        #if canImport(os)
        let logger = Logger(subsystem: subsystem, category: category)
        logger.log(level: level.osType, "\(title, privacy: .public)")
        let chunkSize = 800
        let chars = Array(content)
        if chars.count <= chunkSize {
            logger.log(level: level.osType, "\(content, privacy: .public)")
        } else {
            let total = (chars.count + chunkSize - 1) / chunkSize
            var index = 1
            var start = 0
            while start < chars.count {
                let end = min(start + chunkSize, chars.count)
                let piece = String(chars[start..<end])
                logger.log(level: level.osType, "[\(index)/\(total)] \(piece, privacy: .public)")
                index += 1
                start = end
            }
        }
        #endif
    }

    private static func context(_ file: String, _ function: String, _ line: Int) -> [String: JSONValue] {
        ["file": .string((file as NSString).lastPathComponent),
         "function": .string(function),
         "line": .int(line)]
    }

    private static func now() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    private static func installLifecycleFlush() {
        #if canImport(UIKit)
        lock.lock()
        let already = lifecycleInstalled
        lifecycleInstalled = true
        lock.unlock()
        guard !already else { return }
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
        ) { _ in
            Task { await LoggerRuntime.flush() }
        }
        #endif
    }
}
