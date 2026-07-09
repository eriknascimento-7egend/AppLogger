import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Lightweight device metadata attached to every batch.
public struct DeviceInfo: Sendable, Codable {
    /// Hardware identifier, e.g. "iPhone15,2".
    public var model: String
    /// Marketing name, e.g. "iPhone 14 Pro" (falls back to `model` if unknown).
    public var model_name: String
    public var os: String
    public var app_version: String
    public var locale: String

    public init(model: String, model_name: String, os: String, app_version: String, locale: String) {
        self.model = model
        self.model_name = model_name
        self.os = os
        self.app_version = app_version
        self.locale = locale
    }

    /// Best-effort snapshot of the running device.
    public static func current() -> DeviceInfo {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let appVersion = "\(version) (\(build))"

        #if canImport(UIKit)
        let os = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #else
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let os = "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        #endif

        let id = hardwareIdentifier()
        return DeviceInfo(
            model: id,
            model_name: Self.marketingName[id] ?? id,
            os: os,
            app_version: appVersion,
            locale: Locale.current.identifier
        )
    }

    /// Hardware identifier. On the simulator `uname` returns the host arch (arm64/x86_64),
    /// so read the simulated device from the environment instead.
    static func hardwareIdentifier() -> String {
        #if targetEnvironment(simulator)
        if let simID = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"], !simID.isEmpty {
            return simID
        }
        #endif
        var sysinfo = utsname()
        uname(&sysinfo)
        let machine = withUnsafePointer(to: &sysinfo.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return machine.isEmpty ? "unknown" : machine
    }

    /// Identifier → marketing name. Covers recent iPhones/iPads; unknowns fall back to the identifier.
    static let marketingName: [String: String] = [
        // iPhone SE
        "iPhone8,4": "iPhone SE (1st gen)",
        "iPhone12,8": "iPhone SE (2nd gen)",
        "iPhone14,6": "iPhone SE (3rd gen)",
        // iPhone X–11
        "iPhone10,3": "iPhone X", "iPhone10,6": "iPhone X",
        "iPhone11,2": "iPhone XS",
        "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max",
        "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11",
        "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max",
        // iPhone 12
        "iPhone13,1": "iPhone 12 mini",
        "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro",
        "iPhone13,4": "iPhone 12 Pro Max",
        // iPhone 13
        "iPhone14,4": "iPhone 13 mini",
        "iPhone14,5": "iPhone 13",
        "iPhone14,2": "iPhone 13 Pro",
        "iPhone14,3": "iPhone 13 Pro Max",
        // iPhone 14
        "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro",
        "iPhone15,3": "iPhone 14 Pro Max",
        // iPhone 15
        "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max",
        // iPhone 16
        "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,1": "iPhone 16 Pro",
        "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,5": "iPhone 16e",
        // iPad (common recent)
        "iPad13,1": "iPad Air (4th gen)", "iPad13,2": "iPad Air (4th gen)",
        "iPad13,16": "iPad Air (5th gen)", "iPad13,17": "iPad Air (5th gen)",
        "iPad14,3": "iPad Pro 11 (4th gen)", "iPad14,4": "iPad Pro 11 (4th gen)",
        "iPad14,5": "iPad Pro 12.9 (6th gen)", "iPad14,6": "iPad Pro 12.9 (6th gen)",
        "iPad13,18": "iPad (10th gen)", "iPad13,19": "iPad (10th gen)",
        "iPad14,1": "iPad mini (6th gen)", "iPad14,2": "iPad mini (6th gen)",
    ]
}
