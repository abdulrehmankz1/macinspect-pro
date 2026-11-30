import SwiftUI
import MacInspectKit

struct SettingsView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var isConfirmingReset = false

    var body: some View {
        ScreenScaffold(title: "Settings", subtitle: "Demo Mode, privacy and benchmark defaults. Settings stay on this Mac.") {
            demoCard
            privacyCard
            benchmarkCard
            smartctlCard
            sessionCard
            privacyStatement
        }
        .confirmationDialog("Reset the current inspection?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button("Reset Session", role: .destructive) { store.resetSession() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All results, benchmarks and manual verdicts are deleted. Settings are kept.")
        }
    }

    private var demoCard: some View {
        InspectorCard(title: "Demo Mode", systemImage: "theatermasks") {
            Toggle(isOn: $store.isDemoMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use simulated data")
                    Text("For learning the app or presenting it. Switching modes clears the current session so real and simulated results never mix.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            if store.isDemoMode {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    SectionTitle(text: "Profile")
                    ForEach(store.demoProfiles) { profile in
                        profileRow(profile)
                    }
                }
                Label("Every result, chart and report produced in Demo Mode is labelled SIMULATED and does not describe this Mac.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundColor(.purple)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.isDemoMode)
    }

    private func profileRow(_ profile: DemoProfile) -> some View {
        let isSelected = profile.id == store.selectedDemoProfileID
        return Button {
            store.selectedDemoProfileID = profile.id
        } label: {
            HStack(spacing: Spacing.md) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(isSelected ? .accentColor : .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.title).font(.callout.weight(.medium))
                    Text(profile.subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var privacyCard: some View {
        InspectorCard(title: "Serial Number Privacy", systemImage: "barcode") {
            Picker("Show serial numbers as", selection: $store.serialPrivacy) {
                ForEach(SerialPrivacy.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            Text("Applies to every screen and to exported reports. Example: \(Redaction.apply("C02XK0ABCDEF", privacy: store.serialPrivacy))")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var benchmarkCard: some View {
        InspectorCard(title: "Benchmark Defaults", systemImage: "speedometer") {
            HStack {
                Text("Duration per test")
                Slider(value: $store.benchmarkDurationSeconds, in: BenchmarkConfiguration.allowedDuration, step: 1)
                    .accessibilityLabel("Benchmark duration")
                    .accessibilityValue("\(Int(store.benchmarkDurationSeconds)) seconds")
                Text("\(Int(store.benchmarkDurationSeconds)) s")
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
            Picker("Disk test file size", selection: $store.diskTestSizeMB) {
                ForEach(InspectionStore.diskSizeOptionsMB, id: \.self) { size in
                    Text(Format.diskSize(megabytes: size)).tag(size)
                }
            }
            .frame(maxWidth: 320)
            TextField("Inspector name", text: $store.inspectorName, prompt: Text("Shown on exported reports; not saved on this Mac"))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 420)
        }
        .disabled(store.isBenchmarking)
    }

    private var smartctlCard: some View {
        InspectorCard(title: "Detailed SSD Health (smartctl)", systemImage: "internaldrive") {
            Toggle(isOn: $store.allowThirdPartySmartctl) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use smartctl if it is installed on this Mac")
                    Text("Reads the NVMe wear log (percentage used, media errors, spare capacity) with smartmontools. Off by default. MacInspect Pro never installs it.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            Label("smartctl lives in a user-writable folder on the Mac being inspected, so a modified copy could report false values and would run with this app's camera and microphone permissions. It only runs when this is on, after its file ownership and permissions pass a safety check. Its readings can lower the SSD verdict but never raise it to PASS on their own. Takes effect on the next scan.", systemImage: "exclamationmark.shield")
                .font(.caption)
                .foregroundColor(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(store.isDemoMode || store.isCollecting)
    }

    private var sessionCard: some View {
        InspectorCard(title: "Session", systemImage: "clock.arrow.circlepath") {
            Text("Results live only while the app is open and are never restored on the next launch, because a saved file on the inspected Mac could be edited to fake a clean report. Export the PDF before quitting.")
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Reset Session…", role: .destructive) { isConfirmingReset = true }
                .disabled(!store.hasInspectionData && !store.isCollecting && !store.isBenchmarking)
        }
    }

    private var privacyStatement: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("No data leaves this Mac").font(.callout.weight(.semibold))
                Text("MacInspect Pro reads hardware facts with read-only system tools, never needs administrator rights, never connects to the network and never uploads results. Reports are only saved where you choose.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: "hand.raised.fill").foregroundColor(.accentColor)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}
