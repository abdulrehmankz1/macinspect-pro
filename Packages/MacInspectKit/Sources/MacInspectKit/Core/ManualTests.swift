import Foundation

/// Interactive physical checks that software cannot verify on its own; the user confirms each outcome.
public enum ManualTestID: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case displayColors, displayDeadPixels, displayUniformity, displayBrightness, displayFlicker, displayRetention
    case keyboardKeys, keyboardBacklight
    case trackpadPointer, trackpadClicks, trackpadGestures, trackpadForceTouch
    case cameraPreview, microphoneRecording, speakerLeft, speakerRight, headphoneOutput
    case portUSBC, portThunderbolt, portHDMI, portSDCard, portMagSafe, externalDisplay, wifiConnection, bluetoothDevice
    case chassisSerialMatch, physicalScrews, physicalLiquidDamage, physicalHinge, physicalChassis, physicalKeyboardWear, physicalCharger

    public var id: String { rawValue }
    public var resultID: String { "manual.\(rawValue)" }

    public var area: InspectionArea {
        switch self {
        case .displayColors, .displayDeadPixels, .displayUniformity, .displayBrightness, .displayFlicker, .displayRetention: .display
        case .keyboardKeys, .keyboardBacklight: .keyboard
        case .trackpadPointer, .trackpadClicks, .trackpadGestures, .trackpadForceTouch: .trackpad
        case .cameraPreview: .camera
        case .microphoneRecording, .speakerLeft, .speakerRight, .headphoneOutput: .audio
        case .portUSBC, .portThunderbolt, .portHDMI, .portSDCard, .portMagSafe, .externalDisplay, .wifiConnection, .bluetoothDevice: .connectivity
        case .chassisSerialMatch, .physicalScrews, .physicalLiquidDamage, .physicalHinge, .physicalChassis, .physicalKeyboardWear, .physicalCharger: .hardware
        }
    }

    public var title: String {
        switch self {
        case .displayColors: "Solid Color Fields"
        case .displayDeadPixels: "Dead & Stuck Pixels"
        case .displayUniformity: "Uniformity & Backlight Bleed"
        case .displayBrightness: "Brightness Range"
        case .displayFlicker: "Flicker Inspection"
        case .displayRetention: "Image Retention"
        case .keyboardKeys: "Key-by-Key Test"
        case .keyboardBacklight: "Keyboard Backlight"
        case .trackpadPointer: "Cursor Movement & Surface"
        case .trackpadClicks: "Click, Double-Click, Right-Click"
        case .trackpadGestures: "Scrolling & Multi-Touch Gestures"
        case .trackpadForceTouch: "Force Touch"
        case .cameraPreview: "FaceTime Camera"
        case .microphoneRecording: "Microphone Record & Playback"
        case .speakerLeft: "Left Speaker"
        case .speakerRight: "Right Speaker"
        case .headphoneOutput: "Headphone Jack Output"
        case .portUSBC: "USB-C Ports"
        case .portThunderbolt: "Thunderbolt Data"
        case .portHDMI: "HDMI Port"
        case .portSDCard: "SD Card Reader"
        case .portMagSafe: "MagSafe Charging"
        case .externalDisplay: "External Display Output"
        case .wifiConnection: "Wi-Fi Connection"
        case .bluetoothDevice: "Bluetooth Device"
        case .chassisSerialMatch: "Serial on Case Matches"
        case .physicalScrews: "Bottom Case Screws"
        case .physicalLiquidDamage: "Liquid Damage Signs"
        case .physicalHinge: "Hinge & Display Wobble"
        case .physicalChassis: "Chassis Dents & Bends"
        case .physicalKeyboardWear: "Keyboard & Palm Rest Wear"
        case .physicalCharger: "Charger & Cable"
        }
    }

    /// Port tests that only apply to models with that hardware; others return true.
    public func applies(to spec: MacModelSpec?) -> Bool {
        guard let spec else { return true }
        switch self {
        case .portHDMI: return spec.ports.hdmi
        case .portSDCard: return spec.ports.sdCardReader
        case .portMagSafe: return spec.ports.magSafe
        case .trackpadForceTouch: return spec.hasForceTouchTrackpad
        default: return true
        }
    }
}

/// Model-level hardware facts used for spec comparison and test applicability. Filled by `MacCatalog`.
public struct MacModelSpec: Codable, Sendable, Hashable {
    public struct PortLayout: Codable, Sendable, Hashable {
        public var thunderboltOrUSBC: Int
        public var usbA: Int
        public var hdmi: Bool
        public var sdCardReader: Bool
        public var magSafe: Bool
        public var headphoneJack: Bool

        public init(thunderboltOrUSBC: Int, usbA: Int = 0, hdmi: Bool, sdCardReader: Bool, magSafe: Bool, headphoneJack: Bool = true) {
            self.thunderboltOrUSBC = thunderboltOrUSBC; self.usbA = usbA; self.hdmi = hdmi
            self.sdCardReader = sdCardReader; self.magSafe = magSafe; self.headphoneJack = headphoneJack
        }
    }

    /// Valid CPU/GPU core combinations for this model; any reported configuration outside this list is flagged.
    public struct CoreConfiguration: Codable, Sendable, Hashable {
        public var cpuCores: Int
        public var performanceCores: Int?
        public var efficiencyCores: Int?
        public var gpuCores: Int?

        public init(cpuCores: Int, performanceCores: Int? = nil, efficiencyCores: Int? = nil, gpuCores: Int? = nil) {
            self.cpuCores = cpuCores; self.performanceCores = performanceCores
            self.efficiencyCores = efficiencyCores; self.gpuCores = gpuCores
        }
    }

    public var modelIdentifiers: [String]
    public var marketingName: String
    public var year: Int
    public var chipFamily: String
    public var isAppleSilicon: Bool
    public var coreConfigurations: [CoreConfiguration]
    public var memoryOptionsGB: [Int]
    public var storageOptionsGB: [Int]
    public var ports: PortLayout
    public var hasTouchBar: Bool
    public var hasTouchID: Bool
    public var hasFans: Bool
    public var hasForceTouchTrackpad: Bool
    public var hasKeyboardBacklight: Bool
    /// Known model-wide issues worth inspecting (e.g. butterfly keyboard, flexgate).
    public var knownIssues: [String]
    /// Factory battery design capacity in mAh, used to flag possibly non-original batteries.
    public var batteryDesignCapacitymAh: Int?

    public init(
        modelIdentifiers: [String], marketingName: String, year: Int, chipFamily: String, isAppleSilicon: Bool,
        coreConfigurations: [CoreConfiguration], memoryOptionsGB: [Int], storageOptionsGB: [Int], ports: PortLayout,
        hasTouchBar: Bool, hasTouchID: Bool, hasFans: Bool, hasForceTouchTrackpad: Bool = true,
        hasKeyboardBacklight: Bool = true, knownIssues: [String] = [], batteryDesignCapacitymAh: Int? = nil
    ) {
        self.modelIdentifiers = modelIdentifiers; self.marketingName = marketingName; self.year = year
        self.chipFamily = chipFamily; self.isAppleSilicon = isAppleSilicon; self.coreConfigurations = coreConfigurations
        self.memoryOptionsGB = memoryOptionsGB; self.storageOptionsGB = storageOptionsGB; self.ports = ports
        self.hasTouchBar = hasTouchBar; self.hasTouchID = hasTouchID; self.hasFans = hasFans
        self.hasForceTouchTrackpad = hasForceTouchTrackpad; self.hasKeyboardBacklight = hasKeyboardBacklight
        self.knownIssues = knownIssues; self.batteryDesignCapacitymAh = batteryDesignCapacitymAh
    }
}

public enum ManualResultFactory {
    /// Builds the CheckResult for a user-confirmed manual test.
    public static func make(
        _ test: ManualTestID,
        status: TestStatus,
        notes: String? = nil,
        evidence: [Evidence] = [],
        isSimulated: Bool = false
    ) -> CheckResult {
        var allEvidence = evidence
        if let notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            allEvidence.append(Evidence("Inspector notes", notes))
        }
        let summary: String = switch status {
        case .pass: "Confirmed working by the inspector."
        case .warning: "Inspector noted a minor issue."
        case .fail: "Inspector reported a defect."
        case .notTested: "Skipped; return to this test later."
        case .unknown: "Inspector could not determine the result."
        case .notSupported: "Not available on this model."
        }
        return CheckResult(
            id: test.resultID, area: test.area, title: test.title, status: status, summary: summary,
            evidence: allEvidence,
            limitations: ["Manual result based on the inspector's own observation."],
            source: .manual, isSimulated: isSimulated
        )
    }
}
