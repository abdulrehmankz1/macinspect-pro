import SwiftUI
import MacInspectKit

/// Trackpad surface coverage, clicks, gestures and Force Touch.
struct TrackpadTestView: View {
    @EnvironmentObject private var store: InspectionStore
    @StateObject private var model = TrackpadTestModel()

    init() {}

    var body: some View {
        InteractiveTestPage(
            title: "Trackpad Test",
            systemImage: "rectangle.and.hand.point.up.left",
            subtitle: "Keep the pointer inside the test surface. Every touch, click, scroll and gesture there is detected and listed below; nothing is recorded until you choose a verdict."
        ) {
            InspectorCard(title: "Test Surface", systemImage: "hand.point.up.left", status: nil) {
                InteractiveStepList(steps: [
                    "Move the pointer to targets 1–5 in order.",
                    "Slide one finger over the entire trackpad, including all edges and corners, until the coverage map is filled.",
                    "Click, double-click, two-finger click, scroll both ways, pinch, rotate and two-finger double-tap.",
                    "Press firmly until you feel a second click (Force Touch)."
                ])
                TrackpadTestSurface(model: model)
                    .frame(minHeight: 300, idealHeight: 340)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12))
                    )
                    .accessibilityLabel("Trackpad test surface")
                HStack {
                    Text("Pointer targets: \(model.targetsHit)/\(TrackpadTestModel.targets.count) · Max fingers: \(model.maxSimultaneousTouches) · Pressure stage: \(model.maxPressureStage)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Reset", role: .destructive) { model.reset() }
                }
            }
            HStack(alignment: .top, spacing: Spacing.lg) {
                coverageCard
                gesturesCard
            }
            verdictCard
        }
    }

    private var coverageCard: some View {
        InspectorCard(title: "Surface Coverage", systemImage: "square.grid.3x3", status: nil) {
            TrackpadCoverageMap(hits: model.cellHits)
                .frame(height: 150)
            Text("\(Int((model.coverage * 100).rounded()))% covered (\(model.coveredCells)/\(model.cellHits.count) zones) · Pass needs \(Int(TrackpadTestModel.coverageRequirement * 100))%")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
            Text("Zones that never light up while your finger crosses them can indicate a dead area on the sensor.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var gesturesCard: some View {
        InspectorCard(title: "Detected Input", systemImage: "checklist", status: nil) {
            ForEach(TrackpadGesture.allCases) { gesture in
                InteractiveCheckRow(title: gesture.title, isDetected: model.detected.contains(gesture))
            }
        }
    }

    private var verdictCard: some View {
        InspectorCard(title: "Verdicts", systemImage: "checkmark.seal", status: nil) {
            ManualVerdictBar(
                test: .trackpadPointer,
                evidence: [
                    Evidence("Surface coverage", "\(Int((model.coverage * 100).rounded()))% (\(model.coveredCells)/\(model.cellHits.count) zones)"),
                    Evidence("Pointer targets reached", "\(model.targetsHit)/\(TrackpadTestModel.targets.count)"),
                    Evidence("Most simultaneous touches", "\(model.maxSimultaneousTouches)")
                ],
                passEnabled: model.coverage >= TrackpadTestModel.coverageRequirement,
                passRequirement: "Pass unlocks at 90% surface coverage."
            )
            ManualVerdictBar(
                test: .trackpadClicks,
                evidence: [Evidence("Detected", detectedList([.click, .doubleClick, .rightClick]))],
                passEnabled: ([.click, .doubleClick, .rightClick] as [TrackpadGesture]).allSatisfy { model.detected.contains($0) },
                passRequirement: "Pass unlocks after a click, a double-click and a two-finger click are detected."
            )
            ManualVerdictBar(
                test: .trackpadGestures,
                evidence: [Evidence("Detected", detectedList([.scrollVertical, .scrollHorizontal, .momentumScroll, .pinch, .rotate, .smartZoom, .swipe]))],
                passEnabled: hasScroll && model.detected.contains(.pinch) && model.detected.contains(.rotate),
                passRequirement: "Pass unlocks after scrolling, pinch and rotate are detected."
            )
            ManualVerdictBar(
                test: .trackpadForceTouch,
                evidence: [Evidence("Highest pressure stage", "\(model.maxPressureStage)")],
                passEnabled: model.detected.contains(.forceClick),
                passRequirement: "Pass unlocks once a force click (stage 2) is detected."
            )
        }
    }

    private var hasScroll: Bool { model.detected.contains(.scrollVertical) || model.detected.contains(.scrollHorizontal) }

    private func detectedList(_ gestures: [TrackpadGesture]) -> String {
        let found = gestures.filter { model.detected.contains($0) }.map(\.title)
        return found.isEmpty ? "None yet" : found.joined(separator: ", ")
    }
}

/// 10×6 map of the physical trackpad surface; top row is the edge farthest from you.
private struct TrackpadCoverageMap: View {
    let hits: [Int]

    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<TrackpadTestModel.rows, id: \.self) { visualRow in
                HStack(spacing: 2) {
                    ForEach(0..<TrackpadTestModel.columns, id: \.self) { column in
                        let row = TrackpadTestModel.rows - 1 - visualRow
                        let count = hits[row * TrackpadTestModel.columns + column]
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(count > 0 ? Color.green.opacity(min(0.3 + Double(count) / 60, 0.85)) : Color.primary.opacity(0.08))
                    }
                }
            }
        }
        .aspectRatio(CGFloat(TrackpadTestModel.columns) / CGFloat(TrackpadTestModel.rows) * 0.95, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Coverage map, \(hits.filter { $0 > 0 }.count) of \(hits.count) zones touched")
    }
}
