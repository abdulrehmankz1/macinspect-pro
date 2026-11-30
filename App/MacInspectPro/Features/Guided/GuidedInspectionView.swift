import SwiftUI
import MacInspectKit

/// Six-step workflow with a vertical stepper and the selected step's detail.
struct GuidedInspectionView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var activeSuite: InteractiveSuite?

    var body: some View {
        ScreenScaffold(
            title: "Guided Inspection",
            subtitle: "Six steps from detection to report. Skip any step and come back to it later."
        ) {
            HStack(alignment: .top, spacing: Spacing.xl) {
                GuidedStepper()
                    .frame(width: 240)
                GuidedStepDetailView(step: store.guidedStep) { suite in
                    activeSuite = suite
                }
                .id(store.guidedStep)
                .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.2), value: store.guidedStep)
        }
        .sheet(item: $activeSuite) { suite in
            InteractiveTestSheet(suite: suite)
                .environmentObject(store)
        }
    }
}

/// Vertical list of steps showing each step's progress state.
struct GuidedStepper: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(GuidedStep.allCases) { step in
                stepButton(step)
                if step.next != nil {
                    Rectangle()
                        .fill(Color.primary.opacity(0.1))
                        .frame(width: 2, height: 14)
                        .padding(.leading, Spacing.md + 13)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func stepButton(_ step: GuidedStep) -> some View {
        let state = store.stepState(for: step)
        let isSelected = store.guidedStep == step
        return Button {
            store.guidedStep = step
        } label: {
            HStack(spacing: Spacing.md) {
                ZStack {
                    Circle()
                        .fill(state == .complete ? state.tint : Color.primary.opacity(0.06))
                    if state == .complete {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                    } else {
                        Text("\(step.number)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(isSelected ? .accentColor : .secondary)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(step.title)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                    Label(state.label, systemImage: state.symbol)
                        .font(.caption)
                        .foregroundColor(state.tint)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.number), \(step.title), \(state.label)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
