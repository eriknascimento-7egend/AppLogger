import Foundation

/// Actor that buffers events in memory, batches them, gzips, and POSTs to the ingest
/// endpoint. No disk persistence (health-data decision): a hard app kill loses the
/// still-buffered tail — acceptable for dev/QA. Best-effort flush on background.
public actor RemoteLogTransport: LogTransport {
    private let endpoint: URL
    private let key: IngestKey
    private let device: DeviceInfo
    private let scrubber: PIIScrubber
    private let session = UUID().uuidString
    private let urlSession: URLSession

    private let batchSize: Int
    private let flushInterval: TimeInterval
    private let maxBuffer: Int

    private var buffer: [LogEvent] = []
    private var flushTask: Task<Void, Never>?

    /// Testing hook: number of events still buffered (0 = all delivered).
    var pendingCount: Int { buffer.count }

    public init(
        endpoint: URL,
        key: IngestKey,
        device: DeviceInfo = .current(),
        scrubber: PIIScrubber = .default,
        batchSize: Int = 25,
        flushInterval: TimeInterval = 5,
        maxBuffer: Int = 1000,
        urlSession: URLSession = .shared
    ) {
        self.endpoint = endpoint
        self.key = key
        self.device = device
        self.scrubber = scrubber
        self.batchSize = batchSize
        self.flushInterval = flushInterval
        self.maxBuffer = maxBuffer
        self.urlSession = urlSession
    }

    public func enqueue(_ event: LogEvent) async {
        var e = event
        e.message = scrubber.scrub(e.message)
        e.fields = scrubber.scrub(fields: e.fields)

        buffer.append(e)
        if buffer.count > maxBuffer {
            buffer.removeFirst(buffer.count - maxBuffer) // drop oldest under pressure
        }
        if buffer.count >= batchSize {
            await flush()
        } else {
            scheduleFlush()
        }
    }

    /// External flush (e.g. app backgrounding). Cancels the pending timer task —
    /// safe because this runs on a *different* task — then sends immediately.
    public func flush() async {
        flushTask?.cancel()
        flushTask = nil
        _ = try? await flushNow()
    }

    private func scheduleFlush() {
        guard flushTask == nil else { return }
        let interval = flushInterval
        flushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard let self else { return }
            await self.timerFlush()
        }
    }

    /// Timer-driven flush. Must NOT cancel the current task: doing so makes
    /// `URLSession.upload` abort with `URLError.cancelled` before the request is
    /// ever sent. Just clear the reference and send.
    private func timerFlush() async {
        flushTask = nil
        _ = try? await flushNow()
    }

    /// Sends the current buffer. Returns the count the server accepted.
    /// On network / 5xx failure the batch is re-queued (bounded); on 4xx it is dropped.
    @discardableResult
    func flushNow() async throws -> Int {
        guard !buffer.isEmpty else { return 0 }
        let batch = buffer
        buffer.removeAll(keepingCapacity: true)

        let payload = IngestBatch(session_id: session, device: device, events: batch)
        do {
            let json = try JSONEncoder().encode(payload)
            var req = URLRequest(url: endpoint)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(key.raw)", forHTTPHeaderField: "Authorization")

            let body: Data
            if let gz = Gzip.compress(json) {
                req.setValue("gzip", forHTTPHeaderField: "Content-Encoding")
                body = gz
            } else {
                body = json
            }

            let (_, response) = try await urlSession.upload(for: req, from: body)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) {
                return batch.count
            }
            if status >= 500 || status == 429 {
                requeue(batch) // transient — try again later
            }
            // 4xx (bad/revoked key) => drop silently
            return 0
        } catch {
            requeue(batch)   // offline / timeout => keep for next flush
            throw error
        }
    }

    /// Uploads a screenshot (error context) to the `upload-screenshot` function and
    /// returns its public URL. Same host as the ingest endpoint, authed with the key.
    func uploadScreenshot(_ data: Data) async -> String? {
        var comps = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        let dir = (comps?.path as NSString?)?.deletingLastPathComponent ?? ""
        comps?.path = dir + "/upload-screenshot"
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key.raw)", forHTTPHeaderField: "Authorization")
        do {
            let (respData, response) = try await urlSession.upload(for: req, from: data)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            let obj = try JSONSerialization.jsonObject(with: respData) as? [String: Any]
            return obj?["url"] as? String
        } catch {
            return nil
        }
    }

    private func requeue(_ batch: [LogEvent]) {
        buffer.insert(contentsOf: batch, at: 0)
        if buffer.count > maxBuffer {
            buffer.removeFirst(buffer.count - maxBuffer)
        }
    }
}
