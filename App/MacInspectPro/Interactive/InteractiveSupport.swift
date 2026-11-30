import AppKit
import SwiftUI
import MacInspectKit

/// Page layout shared by interactive tests: demo banner, header, scrolling content.
struct InteractiveTestPage<Content: View>: View {
    @EnvironmentObject private var store: InspectionStore
    private let title: String
    private let systemImage: String
    private let subtitle: String
    private let content: Content

    init(title: String, systemImage: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.isDemoMode {
                SimulatedDataBanner()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    header
                    if store.isDemoMode {
                        Label(
                            "Demo Mode is on. Manual results you record here are labeled SIMULATED in results and reports.",
                            systemImage: "info.circle"
                        )
                        .font(.callout)
                        .foregroundColor(.purple)
                    }
                    content
                }
                .padding(Spacing.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(.accentColor)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Numbered how-to steps.
struct InteractiveStepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text("\(index + 1).")
                        .font(.callout.monospacedDigit())
                        .foregroundColor(.secondary)
                        .frame(minWidth: 18, alignment: .trailing)
                    Text(step)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// A detected / not-yet-detected row for automatic evidence.
struct InteractiveCheckRow: View {
    let title: String
    let isDetected: Bool
    var detail: String?

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: isDetected ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isDetected ? .green : .secondary)
            Text(title).font(.callout)
            Spacer(minLength: Spacing.sm)
            if let detail {
                Text(detail).font(.caption).foregroundColor(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDetected ? "Detected" : "Not detected yet")
    }
}

/// Inline notice for permission problems and errors.
struct InteractiveNotice: View {
    let message: String
    var systemImage = "exclamationmark.triangle.fill"
    var tint: Color = .orange

    var body: some View {
        Label(message, systemImage: systemImage)
            .font(.callout)
            .foregroundColor(tint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

enum InteractiveTime {
    static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .standard)
    }
}

enum PrivacySettingsLink {
    case camera, microphone

    var url: URL? {
        switch self {
        case .camera: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
        case .microphone: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        }
    }

    var instructions: String {
        let pane = self == .camera ? "Camera" : "Microphone"
        return "Open System Settings › Privacy & Security › \(pane) (System Preferences › Security & Privacy › Privacy on macOS 12), enable MacInspect Pro, then return here."
    }

    @MainActor
    func open() {
        if let url { NSWorkspace.shared.open(url) }
    }
}

extension NSScreen {
    var inspectorDisplayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    var inspectorIsBuiltIn: Bool {
        guard let id = inspectorDisplayID else { return false }
        return CGDisplayIsBuiltin(id) != 0
    }

    var inspectorPixelSize: String {
        let scale = backingScaleFactor
        return "\(Int(frame.width * scale))×\(Int(frame.height * scale))"
    }
}
