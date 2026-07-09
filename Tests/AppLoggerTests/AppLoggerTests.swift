import Foundation
import Testing
@testable import AppLogger

@Suite("AppLogger unit")
struct AppLoggerUnitTests {

    @Test func ingestKeyValidation() {
        #expect(IngestKey("ilog_abc123") != nil)
        #expect(IngestKey("  ilog_abc123  ")?.raw == "ilog_abc123")
        #expect(IngestKey("nope") == nil)
        #expect(IngestKey("ilog_") == nil)
        #expect(IngestKey("") == nil)
    }

    @Test func jsonValueLiterals() throws {
        let fields: [String: JSONValue] = ["http_status": 200, "url": "/x", "ok": true]
        let data = try JSONEncoder().encode(fields)
        let back = try JSONDecoder().decode([String: JSONValue].self, from: data)
        #expect(back["http_status"] == .int(200))
        #expect(back["url"] == .string("/x"))
        #expect(back["ok"] == .bool(true))
    }

    @Test func crc32KnownVector() {
        // CRC-32 of "123456789" is 0xCBF43926 (standard test vector).
        let crc = Gzip.crc32(Data("123456789".utf8))
        #expect(crc == 0xCBF4_3926)
    }

    @Test func gzipProducesGzipMagic() throws {
        let gz = try #require(Gzip.compress(Data("hello world hello world".utf8)))
        #expect(gz[0] == 0x1f && gz[1] == 0x8b && gz[2] == 0x08)
    }

    @Test func scrubberMasksText() {
        let s = PIIScrubber.default.scrub("user joao@mail.com token Bearer abc.def-123 id 351912345678")
        #expect(!s.contains("joao@mail.com"))
        #expect(!s.contains("abc.def-123"))
        #expect(!s.contains("351912345678"))
    }

    @Test func scrubberRedactsSensitiveKeys() {
        let out = PIIScrubber.default.scrub(fields: ["email": "a@b.com", "http_status": 200])
        #expect(out?["email"] == .string("«redacted»"))
        #expect(out?["http_status"] == .int(200))
    }
}

/// Live end-to-end against the real ingest endpoint. Proves JSON + gzip framing +
/// auth are accepted by the backend. Opt-in: set INGEST_KEY (a valid ilog_… key) in the
/// environment to run; skipped otherwise so no secret lives in the repo.
@Suite("AppLogger e2e", .tags(.network))
struct AppLoggerE2ETests {

    static var envKey: String? { ProcessInfo.processInfo.environment["INGEST_KEY"] }
    static var endpoint: URL {
        ProcessInfo.processInfo.environment["INGEST_ENDPOINT"].flatMap(URL.init(string:))
            ?? URL(string: "https://syeegzmgduzolerhhafu.supabase.co/functions/v1/ingest")!
    }

    /// Regression: the timer/debounce path must actually deliver (an earlier bug had
    /// the scheduled flush cancel its own task, aborting the URLSession upload).
    @Test(.enabled(if: AppLoggerE2ETests.envKey != nil))
    func timerPathDeliversWithoutSelfCancel() async throws {
        let key = try #require(IngestKey(Self.envKey ?? ""))
        let transport = RemoteLogTransport(endpoint: Self.endpoint, key: key, batchSize: 100, flushInterval: 1)
        await transport.enqueue(LogEvent(
            level: .info, category: "timer", message: "SDK e2e: timer-path delivery",
            client_ts: ISO8601DateFormatter().string(from: Date())
        ))
        // Wait past the 1s debounce + the network round-trip.
        try await Task.sleep(nanoseconds: 3_000_000_000)
        let remaining = await transport.pendingCount
        #expect(remaining == 0) // 0 = delivered; would be 1 if the self-cancel bug were present
    }

    @Test(.enabled(if: AppLoggerE2ETests.envKey != nil))
    func gzipBatchAcceptedByServer() async throws {
        let key = try #require(IngestKey(Self.envKey ?? ""))
        let transport = RemoteLogTransport(endpoint: Self.endpoint, key: key, batchSize: 100)

        await transport.enqueue(LogEvent(
            level: .info, category: "network",
            message: "SDK e2e: GET /specialty -> 200 (email hidden@x.com)",
            fields: ["http_status": 200, "method": "GET", "url": "/specialty"],
            client_ts: ISO8601DateFormatter().string(from: Date())
        ))
        await transport.enqueue(LogEvent(
            level: .error, category: "ui", message: "SDK e2e: render failure",
            client_ts: ISO8601DateFormatter().string(from: Date())
        ))

        let accepted = try await transport.flushNow()
        #expect(accepted == 2)
    }

    @Test func invalidKeyIsDropped() async throws {
        let key = try #require(IngestKey("ilog_definitely_invalid_key"))
        let transport = RemoteLogTransport(endpoint: Self.endpoint, key: key, batchSize: 100)
        await transport.enqueue(LogEvent(
            level: .debug, category: "probe", message: "should be rejected",
            client_ts: ISO8601DateFormatter().string(from: Date())
        ))
        // 401 => dropped, not requeued; flushNow returns 0 without throwing.
        let accepted = try await transport.flushNow()
        #expect(accepted == 0)
    }
}

extension Tag {
    @Tag static var network: Self
}
