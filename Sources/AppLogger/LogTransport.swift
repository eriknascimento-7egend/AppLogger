import Foundation

/// A sink for log events. The console path is handled directly by `os.Logger`;
/// this abstracts the remote path so it can be swapped/mocked in tests.
public protocol LogTransport: Sendable {
    func enqueue(_ event: LogEvent) async
    func flush() async
}
