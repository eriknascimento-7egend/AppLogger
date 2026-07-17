import Foundation

/// Public facade. One line to start, then category calls anywhere.
///
///     Log.bootstrap(key: "ilog_9f2a7c…")
///     Log.network.info("GET /specialty → 200", fields: ["http_status": 200])
///     Log.ui.error("Falha a renderizar a célula")
///     Log.network.payload("API GET /specialty", requestDump)
///
/// Every body is `#if DEBUG`, so in a release (App Store) build these are no-ops and
/// the logging code is physically absent from the binary — consumers wrap nothing.
public enum Log {
    /// Fixed ingest host. Override only for local/self-hosted testing.
    public static let defaultEndpoint = URL(string: "https://syeegzmgduzolerhhafu.supabase.co/functions/v1/ingest")!

    /// Start logging. Call once at app launch. Invalid key => logging stays off (no crash in release).
    public static func bootstrap(
        key: String,
        endpoint: URL = Log.defaultEndpoint,
        device: DeviceInfo = .current(),
        scrubber: PIIScrubber = .default,
        subsystem: String? = nil,
        captureScreenshots: Bool = false
    ) {
        #if DEBUG
        guard let ingestKey = IngestKey(key) else {
            assertionFailure("AppLogger: invalid ingest key \"\(key)\" — expected an ilog_… key")
            return
        }
        let transport = RemoteLogTransport(
            endpoint: endpoint, key: ingestKey, device: device, scrubber: scrubber
        )
        LoggerRuntime.configure(transport: transport, subsystem: subsystem, captureScreenshots: captureScreenshots)
        #endif
    }

    /// Force-send buffered events (e.g. before a known teardown). No-op in release.
    public static func flush() async {
        #if DEBUG
        await LoggerRuntime.flush()
        #endif
    }

    /// Identify the app user (e.g. login email) — attached to every subsequent event so
    /// the panel can filter per person. Pass nil on logout. No-op in release.
    public static func setUser(_ id: String?) {
        #if DEBUG
        LoggerRuntime.setUser(id)
        #endif
    }

    // Built-in categories.
    public static let network = LogCategory("network")
    public static let ui = LogCategory("ui")
    public static let data = LogCategory("data")
    public static let general = LogCategory("general")

    /// Ad-hoc category.
    public static func category(_ name: String) -> LogCategory { LogCategory(name) }
}
