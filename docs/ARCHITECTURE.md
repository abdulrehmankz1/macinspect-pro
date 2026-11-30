# MacInspect Pro — Architecture & Implementation Plan

## Environment
- Development host: Windows 11, no Swift/Xcode. All compilation and tests run on GitHub Actions `macos-15` (Xcode 16, Swift 6).
- CI: `swift test` for `MacInspectKit`, then XcodeGen → `xcodebuild` universal Release build → ad-hoc signed `.zip` artifact.
- Deployment target: macOS 12.0. APIs newer than 12 must be wrapped in `if #available` / `@available`.
- Swift 6 language mode everywhere (strict concurrency). Value types are `Sendable`; UI state is `@MainActor`.

## Layout
```
Packages/MacInspectKit/            Pure logic + system probes (unit-tested)
  Core/        Status, CheckResult, SystemSnapshot, Contracts, ManualTests, Assessment   (shared contract — do not rename)
  Probes/      Live data collection: sysctl, IOKit, system_profiler, SMC, CoreWLAN, CoreAudio, security commands
  Parsing/     Pure parsers for command output / system_profiler JSON (fixture-tested)
  Catalog/     MacCatalog: MacBook Air/Pro 2017–2023 model specs
  Evaluation/  Snapshot → [CheckResult] evaluators (pure functions)
  Benchmarks/  CPU, memory, SSD, Metal runners (safe, time-boxed) + demo runner
  Decision/    PurchaseDecisionEngine
  Report/      PDF report generation
  Demo/        Demo profiles (SIMULATED DATA)
  Privacy/     Serial-number redaction
App/MacInspectPro/                 SwiftUI + AppKit app (MVVM)
  App/         @main, window/commands
  Store/       InspectionStore (single source of truth), view models
  DesignSystem/ Shared components (StatusBadge, InspectorCard, SimulatedDataBanner, EvidenceRow)
  Features/    Sidebar sections: Dashboard, Hardware, Battery, SSD, Display, Keyboard & Trackpad, Audio & Camera, Ports, Performance, Security, Report, Settings, Guided Workflow
  Interactive/ Manual physical tests (display fields, keyboard, trackpad, audio, camera, ports)
```

## Data flow
`SnapshotProvider` (live or demo) → `SystemSnapshot` (raw facts, `nil` = unavailable)
→ `DiagnosticEvaluator.evaluate` → automatic `[CheckResult]`
`BenchmarkRunning` → `[BenchmarkResult]` → `BenchmarkEvaluator.evaluate` → benchmark `[CheckResult]`
Interactive views → `InspectionStore.recordManual` → manual `[CheckResult]` (via `ManualResultFactory`)
All results → `PurchaseDecisionEngine.assess` → `PurchaseAssessment` → `InspectionReport` → `PDFReportGenerator`.

Demo Mode swaps only the provider/runner; the same evaluators run, and every result carries `isSimulated = true`. The UI shows `SimulatedDataBanner` whenever simulated data is visible, and the PDF watermarks every page.

## Public API contract (between modules)
```swift
// Probes (Kit)
public struct LiveSnapshotProvider: SnapshotProvider { public init() }

// Catalog (Kit)
public enum MacCatalog {
    public static let all: [MacModelSpec]
    public static func spec(forModelIdentifier id: String) -> MacModelSpec?
    public static func spec(for hardware: HardwareInfo) -> MacModelSpec?
}

// Evaluation (Kit)
public enum DiagnosticEvaluator {
    public static func evaluate(_ snapshot: SystemSnapshot, spec: MacModelSpec?) -> [CheckResult]
}
public enum BenchmarkEvaluator {
    public static func evaluate(_ results: [BenchmarkResult], hardware: HardwareInfo, spec: MacModelSpec?) -> [CheckResult]
}

// Benchmarks (Kit)
public struct LiveBenchmarkRunner: BenchmarkRunning { public init() }
public struct DemoBenchmarkRunner: BenchmarkRunning { public init(profile: DemoProfile) }

// Decision (Kit)
public enum PurchaseDecisionEngine {
    public static func assess(results: [CheckResult], applicableManualTests: [ManualTestID], isSimulated: Bool) -> PurchaseAssessment
}

// Demo (Kit)
public struct DemoProfile: Identifiable, Sendable, Hashable {
    public let id: String; public let title: String; public let subtitle: String
    public let snapshot: SystemSnapshot; public let benchmarks: [BenchmarkResult]; public let manualResults: [CheckResult]
}
public enum DemoProfiles { public static let all: [DemoProfile] }
public struct DemoSnapshotProvider: SnapshotProvider { public init(profile: DemoProfile) }

// Report (Kit)
public enum PDFReportGenerator { public static func makePDF(_ report: InspectionReport) throws -> Data }
public enum ReportTextBuilder { public static func plainText(_ report: InspectionReport) -> String }

// App
@MainActor final class InspectionStore: ObservableObject {
    @Published private(set) var snapshot: SystemSnapshot?
    @Published private(set) var modelSpec: MacModelSpec?
    @Published private(set) var results: [String: CheckResult]
    @Published private(set) var benchmarks: [BenchmarkKind: BenchmarkResult]
    @Published var isDemoMode: Bool
    @Published var serialPrivacy: SerialPrivacy
    func recordManual(_ test: ManualTestID, status: TestStatus, notes: String? = nil, evidence: [Evidence] = [])
    func result(for test: ManualTestID) -> CheckResult?
    var applicableManualTests: [ManualTestID] { get }
}
// Interactive views (no init args; use @EnvironmentObject InspectionStore):
// DisplayTestsView, KeyboardTestView, TrackpadTestView, AudioTestsView, CameraTestView, PortsTestsView
// ManualVerdictBar(test:)  — Pass / Warning / Fail / Skip + notes, writes through store.recordManual
```

## Automatic vs manual
| Area | Automatic (software evidence) | Manual (inspector confirms) |
|---|---|---|
| Hardware | model id, chip, P/E cores, GPU cores, RAM, SSD size, serial, macOS, catalog comparison | — |
| Battery | cycles, design/max capacity, health %, condition, charging, temperature, adapter | — |
| SSD | capacity, free space, SMART status, smartctl NVMe log (if installed), TRIM, read/write benchmark | — |
| Display | built-in panel, resolution, refresh, EDR | colors, dead/stuck pixels, uniformity, brightness, flicker, retention |
| Keyboard | — | every key (keyCode capture), stuck/repeat detection, function row, backlight |
| Trackpad | — | pointer, click/double/right-click, scroll, pinch/rotate/swipe, Force Touch, surface coverage |
| Audio/Camera | device enumeration | camera preview, mic record & playback, left/right speaker, headphones |
| Ports | Thunderbolt buses, connected devices, SD reader presence, external displays | each USB-C/TB port, HDMI, SD, MagSafe, external display, Wi-Fi, Bluetooth |
| Performance | CPU single/multi, memory bandwidth, Metal compute (correctness-verified), stability | — |
| Thermal | thermal state, fan RPM (SMC, read-only), Intel CPU speed limit | — |
| Security | SIP, Gatekeeper, FileVault, Activation Lock, MDM/DEP, profiles, Remote Management, Secure Boot | erase + online Setup Assistant (explained) |

## Known API limitations (disclosed in the app)
- Detailed NVMe SMART is not exposed by macOS; only "Verified/Failing". Full log only if the user installed `smartctl`.
- Activation Lock state is a local indicator. Only the seller removing the Mac from their Apple Account, then an erase and online Setup Assistant, proves it.
- MDM: an organization can still assign the Mac via Apple Business/School Manager; Remote Management appears in Setup Assistant after erase. Software cannot prove permanent release.
- Firmware password (Intel) and Secure Boot policy on Apple Silicon need root or Recovery; shown as UNKNOWN when unreadable (NOT SUPPORTED is reserved for features the model lacks).
- Touch ID, power button, and media keys handled by the system cannot be captured; they become manual confirmations.
- Repairs, non-genuine parts, liquid damage and hinge wear cannot be detected by software.
- RAM cell errors need a dedicated memory tester at boot; the app only verifies installed capacity and bandwidth.

## Safety rules
Read-only probes; fixed allowlist of executables; no root; no network; temp files deleted after disk benchmark; benchmarks time-boxed (3–60 s) and user-started; nothing is uploaded.

## Buyer grade
`PurchaseDecisionEngine` adds a grade to every assessment: A+ (90–100), A (80–89), B (70–79), C (60–69), D (50–59), F (<50), or Incomplete. The score only sets the starting band. Rules then cap it:
- Any critical FAIL (Activation Lock, MDM/DEP, failing SSD) → F.
- Ownership not confirmed, another critical check unconfirmed, system protections disabled, or under 90% of applicable checks completed → Incomplete.
- DO NOT BUY YET caps at D, NEGOTIATE PRICE at B, BUY AFTER VERIFICATION at A. A+ requires GOOD TO CONSIDER.
Each applied cap is listed in `gradeCapReasons`, and `buyerVerdict` gives the buyer one plain sentence. The grade summarizes what was found; it is never a guarantee.

## Repair and authenticity indicators
- Battery: design capacity vs the model's original pack (±8%), pack manufacture date vs model release (Intel only), and implausibly low cycles for the Mac's age. These are non-critical hints, worded as questions for the seller, never accusations.
- Physical inspection (manual): serial on the case vs software serial (only "match: yes/no" is stored), bottom-case screws, liquid damage signs, hinge, chassis, keyboard and palm-rest wear, charger and cable.
- Not detectable by software: replaced displays, third-party parts, prior repairs and liquid damage beyond what the inspector sees.
