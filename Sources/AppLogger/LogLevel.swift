import Foundation
#if canImport(os)
import os
#endif

/// Severity of a log event. Raw values match the backend `level` column.
public enum LogLevel: String, Sendable, Codable, CaseIterable {
    case debug
    case info
    case notice
    case warning
    case error
    case fault

    #if canImport(os)
    /// Mapping to unified logging. os has no `warning`/`notice`, so they fold onto the nearest type.
    var osType: OSLogType {
        switch self {
        case .debug:   return .debug
        case .info:    return .info
        case .notice:  return .default
        case .warning: return .error
        case .error:   return .error
        case .fault:   return .fault
        }
    }
    #endif
}
