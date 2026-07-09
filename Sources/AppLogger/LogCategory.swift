import Foundation

/// A named logging channel, e.g. `Log.network`. Message closures are `@autoclosure`
/// so in release (where the bodies compile to nothing) nothing is even evaluated.
public struct LogCategory: Sendable {
    public let name: String

    init(_ name: String) { self.name = name }

    public func debug(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .debug, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    public func info(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .info, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    public func notice(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .notice, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    public func warning(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .warning, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    public func error(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .error, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    public func fault(
        _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: .fault, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line)
        #endif
    }

    /// Log at a level chosen at runtime (e.g. derived from an HTTP status).
    /// `consoleLevel` overrides the Xcode-console severity only (remote keeps `level`).
    public func log(
        _ level: LogLevel, _ message: @autoclosure () -> String, fields: [String: JSONValue]? = nil,
        consoleLevel: LogLevel? = nil,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emit(level: level, category: name, message: message(),
                           fields: fields, file: file, function: function, line: line,
                           consoleLevel: consoleLevel)
        #endif
    }

    /// Console-only (Xcode) dump — chunked, never sent remotely. Use when the remote
    /// copy already carries the data and you just want it visible while developing.
    public func console(
        _ title: String, _ content: @autoclosure () -> String, level: LogLevel = .debug
    ) {
        #if DEBUG
        LoggerRuntime.emitConsole(category: name, title: title, content: content(), level: level)
        #endif
    }

    /// Large content (request/response dumps). Chunked on the console, whole to remote.
    public func payload(
        _ title: String, _ content: @autoclosure () -> String, level: LogLevel = .debug,
        file: String = #fileID, function: String = #function, line: Int = #line
    ) {
        #if DEBUG
        LoggerRuntime.emitPayload(category: name, title: title, content: content(),
                                  level: level, file: file, function: function, line: line)
        #endif
    }
}
