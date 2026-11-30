import SwiftUI
import MacInspectKit

/// Full-screen display patterns plus a verdict for each display check.
struct DisplayTestsView: View {
    @StateObject private var presenter = DisplayPatternPresenter()
    @State private var startPattern: DisplayPattern = .black

    init() {}

    var body: some View {
        InteractiveTestPage(
            title: "Display Tests",
            systemImage: "display",
            subtitle: "Full-screen color fields and patterns reveal dead or stuck pixels, uniformity problems, banding, flicker and image retention. Patterns open on the built-in display."
        ) {
            launcher
            ForEach(Self.checks, id: \.test) { check in
                InspectorCard(title: check.test.title, systemImage: check.systemImage) {
                    InteractiveStepList(steps: check.steps)
                    ManualVerdictBar(
                        test: check.test,
                        evidence: evidence(for: check),
                        passEnabled: isPassUnlocked(check),
                        passRequirement: requirementText(for: check)
                    )
                }
            }
        }
        .onDisappear { presenter.dismiss() }
    }

    private var launcher: some View {
        InspectorCard(title: "Pattern Sequence", systemImage: "rectangle.on.rectangle") {
            Text("Clean the screen first. In the full-screen view use ← → or Space to move between patterns, click to advance, and Esc to exit. The pointer is hidden and a short hint fades out after a few seconds.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.md) {
                Picker("Start at", selection: $startPattern) {
                    ForEach(DisplayPattern.allCases) { pattern in
                        Text(pattern.title).tag(pattern)
                    }
                }
                .frame(maxWidth: 280)
                Picker("Retention exposure", selection: $presenter.retentionSeconds) {
                    Text("10 s").tag(10)
                    Text("30 s").tag(30)
                    Text("60 s").tag(60)
                }
                .frame(maxWidth: 240)
                Spacer()
                Button {
                    presenter.present(startingAt: startPattern)
                } label: {
                    Label("Start Full-Screen Patterns", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            ProgressView(
                value: Double(presenter.visitedPatterns.count),
                total: Double(DisplayPattern.allCases.count)
            ) {
                Text("Patterns viewed: \(presenter.visitedPatterns.count)/\(DisplayPattern.allCases.count)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text("Nothing flashes: every pattern is static except the slow brightness marker.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func isPassUnlocked(_ check: DisplayCheck) -> Bool {
        if check.test == .displayRetention { return presenter.completedRetentionSeconds != nil }
        return check.requiredPatterns.isSubset(of: presenter.visitedPatterns)
    }

    private func requirementText(for check: DisplayCheck) -> String {
        if check.test == .displayRetention {
            return "Pass unlocks after the checkerboard countdown finishes and the gray screen appears."
        }
        let names = DisplayPattern.allCases.filter { check.requiredPatterns.contains($0) }.map(\.title)
        return "Pass unlocks after viewing: \(names.joined(separator: ", "))."
    }

    private func evidence(for check: DisplayCheck) -> [Evidence] {
        var items: [Evidence] = []
        let viewed = DisplayPattern.allCases.filter { check.requiredPatterns.contains($0) && presenter.visitedPatterns.contains($0) }
        if !viewed.isEmpty {
            items.append(Evidence("Patterns viewed", viewed.map(\.title).joined(separator: ", ")))
        }
        if check.test == .displayRetention, let seconds = presenter.completedRetentionSeconds {
            items.append(Evidence("Checkerboard exposure", "\(seconds) s, then 50% gray"))
        }
        if !items.isEmpty, let screen = presenter.screenDescription {
            items.append(Evidence("Display used", screen))
        }
        return items
    }

    private struct DisplayCheck {
        let test: ManualTestID
        let systemImage: String
        let requiredPatterns: Set<DisplayPattern>
        let steps: [String]
    }

    private static let checks: [DisplayCheck] = [
        DisplayCheck(
            test: .displayColors, systemImage: "paintpalette",
            requiredPatterns: [.black, .white, .red, .green, .blue, .gray50],
            steps: [
                "View the black, white, red, green, blue and gray fields at full brightness.",
                "Each field should be even and accurate, without tint, blotches or a yellow cast.",
                "Pass if colors look clean; Warning for slight tint; Fail for discoloration or lines."
            ]
        ),
        DisplayCheck(
            test: .displayDeadPixels, systemImage: "circle.grid.cross",
            requiredPatterns: [.black, .white, .red, .green, .blue],
            steps: [
                "On black, look for pixels that stay lit (stuck). On white, look for dark dots (dead).",
                "Check the red, green and blue fields for pixels that show the wrong color.",
                "Dust under the coating looks soft and blurry; a defective pixel is a sharp point."
            ]
        ),
        DisplayCheck(
            test: .displayUniformity, systemImage: "sun.dust",
            requiredPatterns: [.darkUniformity, .gray50],
            steps: [
                "Dim the room and set brightness to maximum.",
                "On the dark gray field, look for bright clouds, glow along the edges or corners (backlight bleed).",
                "On mini-LED panels a small halo around bright objects is normal; uneven blotches are not."
            ]
        ),
        DisplayCheck(
            test: .displayBrightness, systemImage: "sun.max",
            requiredPatterns: [.brightnessRange, .gradient],
            steps: [
                "On the brightness range pattern, step brightness from minimum to maximum.",
                "All 16 gray steps should remain distinguishable and the backlight should change smoothly.",
                "On the gradient ramps, visible hard steps indicate banding. On 2016–2018 13\" Pro, uneven light at the bottom edge at mid-lid angles can indicate a failing display cable."
            ]
        ),
        DisplayCheck(
            test: .displayFlicker, systemImage: "waveform.path",
            requiredPatterns: [.flicker],
            steps: [
                "Open the Flicker Inspection pattern and follow its on-screen guidance.",
                "Use a phone camera or slow-motion video at low brightness; rolling bands indicate PWM dimming.",
                "Judge only what is visible or uncomfortable; this test never flashes the screen."
            ]
        ),
        DisplayCheck(
            test: .displayRetention, systemImage: "square.grid.3x3.square",
            requiredPatterns: [.checkerboard, .retentionGray],
            steps: [
                "Choose an exposure time and open the Checkerboard pattern; wait for the countdown.",
                "When the screen turns gray, look for a faint checkerboard ghost.",
                "A ghost that fades within a few seconds is normal; one that persists suggests image retention."
            ]
        )
    ]
}
