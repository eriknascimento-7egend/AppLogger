# AppLogger

Swift Package for the 7egend centralized logging platform. Logs to the Xcode console
(`os.Logger`) locally and, in Debug builds, ships structured events to the remote panel.

## Key property: absent in release

Every public method body is wrapped in `#if DEBUG`. Because a Swift Package compiles
with the **same configuration as the app that consumes it**, an App Store (Release) build
contains no logging code at all — no networking, no keys, nothing. Consumers wrap nothing.

## Install

Swift Package Manager. Add the package and `import AppLogger`.

## Use

```swift
import AppLogger

@main
struct SaudeApp: App {
    init() {
        Log.bootstrap(key: "ilog_…")   // key generated in the panel, per (app, environment)
    }
    // …
}

// anywhere:
Log.network.info("GET /specialty → 200", fields: ["http_status": 200, "method": "GET", "url": "/specialty"])
Log.ui.error("Falha a renderizar a célula")
Log.data.warning("Cache miss")
Log.network.payload("API GET /specialty", requestDump)   // large content: chunked on console, whole to remote
Log.category("sync").debug("custom category")

await Log.flush()   // force-send before a known teardown
```

## Design

- **Transport** — `RemoteLogTransport` (actor): in-memory buffer, batches (25) / time
  (5 s) / background flush, gzip, retry on 5xx/429/offline, drop on 4xx. No disk: a hard
  kill loses the buffered tail (accepted for dev/QA; health-data decision).
- **PII scrubbing** — `PIIScrubber` masks emails, bearer tokens, long digit runs, and
  values of sensitive keys before anything leaves the device. Console (on-device) is raw.
- **Key** — write-only `ilog_…` ingest key; the server resolves app/environment/limits.
  Host is fixed in `Log.defaultEndpoint`.

## Test

```
swift test
```

Includes a live end-to-end test that gzips a batch and posts it to the real ingest
endpoint (tagged `.network`).
