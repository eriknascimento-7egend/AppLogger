import Foundation

/// Anonymises PII before anything leaves the device. Explicit SDK layer, not an afterthought:
/// masks emails, bearer tokens, long digit runs, and values of sensitive-looking keys.
public struct PIIScrubber: Sendable {
    /// Field keys whose values are always masked (case-insensitive substring match).
    public var sensitiveKeys: Set<String>
    /// When false, `Bearer …` tokens in text are left untouched (e.g. dev-only builds
    /// that want the Authorization header visible).
    public var maskBearerTokens: Bool

    public init(
        sensitiveKeys: Set<String> = PIIScrubber.defaultSensitiveKeys,
        maskBearerTokens: Bool = true
    ) {
        self.sensitiveKeys = sensitiveKeys
        self.maskBearerTokens = maskBearerTokens
    }

    /// A scrubber that changes nothing — full transparency (dev only).
    public static let disabled = PIIScrubber(sensitiveKeys: [], maskBearerTokens: false)

    public static let defaultSensitiveKeys: Set<String> = [
        "password", "passwd", "secret", "token", "authorization", "auth",
        "apikey", "api_key", "email", "phone", "ssn", "nif", "name",
        "firstname", "lastname", "address", "dob", "birth",
    ]

    public static let `default` = PIIScrubber()

    private static let email = try! NSRegularExpression(
        pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, options: [.caseInsensitive])
    private static let bearer = try! NSRegularExpression(
        pattern: #"(?i)bearer\s+[A-Z0-9._\-]+"#)
    private static let longDigits = try! NSRegularExpression(
        pattern: #"\d{9,}"#)

    /// Mask PII inside a free-text string.
    public func scrub(_ text: String) -> String {
        var s = text
        s = Self.email.stringByReplacingMatches(
            in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "«email»")
        if maskBearerTokens {
            s = Self.bearer.stringByReplacingMatches(
                in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "Bearer «token»")
        }
        s = Self.longDigits.stringByReplacingMatches(
            in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "«num»")
        return s
    }

    /// Mask PII inside structured fields: sensitive keys are redacted wholesale,
    /// string values elsewhere are text-scrubbed, nested objects/arrays recursed.
    public func scrub(fields: [String: JSONValue]?) -> [String: JSONValue]? {
        guard let fields else { return nil }
        var out: [String: JSONValue] = [:]
        for (k, v) in fields {
            if isSensitive(k) {
                out[k] = .string("«redacted»")
            } else {
                out[k] = scrub(value: v)
            }
        }
        return out
    }

    private func isSensitive(_ key: String) -> Bool {
        let lower = key.lowercased()
        return sensitiveKeys.contains { lower.contains($0) }
    }

    private func scrub(value: JSONValue) -> JSONValue {
        switch value {
        case .string(let s):  return .string(scrub(s))
        case .array(let a):   return .array(a.map { scrub(value: $0) })
        case .object(let o):
            var r: [String: JSONValue] = [:]
            for (k, v) in o { r[k] = isSensitive(k) ? .string("«redacted»") : scrub(value: v) }
            return .object(r)
        default:              return value
        }
    }
}
