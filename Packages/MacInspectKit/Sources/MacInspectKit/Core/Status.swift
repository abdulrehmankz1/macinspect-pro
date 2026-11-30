import Foundation

/// Outcome of a single check. None of `notTested`, `unknown` or `notSupported` is ever a pass.
public enum TestStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case pass
    case warning
    case fail
    /// Not run yet, or skipped by the inspector.
    case notTested
    /// The hardware/OS should report this, but the reading failed or was unreadable.
    case unknown
    /// This model or macOS version does not have the feature.
    case notSupported

    public var label: String {
        switch self {
        case .pass: "PASS"
        case .warning: "WARNING"
        case .fail: "FAIL"
        case .notTested: "NOT TESTED"
        case .unknown: "UNKNOWN"
        case .notSupported: "NOT SUPPORTED"
        }
    }

    /// Higher is worse; used to roll individual checks up into an area status.
    public var severity: Int {
        switch self {
        case .pass: 0
        case .notSupported: 1
        case .notTested: 2
        case .unknown: 3
        case .warning: 4
        case .fail: 5
        }
    }

    public var isCompleted: Bool { self == .pass || self == .warning || self == .fail }
}

public enum InspectionArea: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case hardware, battery, storage, display, keyboard, trackpad, audio, camera, connectivity, performance, thermal, security

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .hardware: "Hardware"
        case .battery: "Battery"
        case .storage: "SSD Health"
        case .display: "Display"
        case .keyboard: "Keyboard"
        case .trackpad: "Trackpad"
        case .audio: "Audio"
        case .camera: "Camera"
        case .connectivity: "Ports & Connectivity"
        case .performance: "Performance"
        case .thermal: "Thermal & Fans"
        case .security: "Security"
        }
    }

    public var systemImage: String {
        switch self {
        case .hardware: "cpu"
        case .battery: "battery.75"
        case .storage: "internaldrive"
        case .display: "display"
        case .keyboard: "keyboard"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .audio: "speaker.wave.2"
        case .camera: "camera"
        case .connectivity: "cable.connector"
        case .performance: "speedometer"
        case .thermal: "thermometer.medium"
        case .security: "lock.shield"
        }
    }
}

public enum ResultSource: String, Codable, Sendable, Hashable {
    case automatic, manual, benchmark
}
