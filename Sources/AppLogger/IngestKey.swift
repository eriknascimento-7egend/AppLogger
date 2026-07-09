import Foundation

/// A validated ingest key. Write-only credential generated in the panel (`ilog_…`).
/// Treated as public — with `#if DEBUG` it isn't even present in the App Store binary.
public struct IngestKey: Sendable, Equatable {
    public let raw: String

    public init?(_ string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("ilog_"), trimmed.count > "ilog_".count else { return nil }
        self.raw = trimmed
    }
}
