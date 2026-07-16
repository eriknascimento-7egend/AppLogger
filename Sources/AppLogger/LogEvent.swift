import Foundation

/// One structured log event as sent to the backend. `app_id`/`environment` are NOT
/// here — the server resolves them from the ingest key.
public struct LogEvent: Sendable, Codable {
    public var level: LogLevel
    public var category: String
    public var message: String
    public var context: [String: JSONValue]?
    public var fields: [String: JSONValue]?
    public var client_ts: String
    /// App-side user identity (e.g. login email) set via `Log.setUser(_:)`.
    public var user: String?

    public init(
        level: LogLevel,
        category: String,
        message: String,
        context: [String: JSONValue]? = nil,
        fields: [String: JSONValue]? = nil,
        client_ts: String,
        user: String? = nil
    ) {
        self.level = level
        self.category = category
        self.message = message
        self.context = context
        self.fields = fields
        self.client_ts = client_ts
        self.user = user
    }
}

/// The batch envelope. `session_id` + `device` are shared by every event in the batch.
struct IngestBatch: Sendable, Codable {
    var session_id: String
    var device: DeviceInfo
    var events: [LogEvent]
}
