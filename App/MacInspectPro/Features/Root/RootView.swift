import SwiftUI

/// Window content: sidebar + detail, with a split view on macOS 13+ and NavigationView on macOS 12.
struct RootView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        navigation
            .toolbar { toolbarContent }
            .alert("MacInspect Pro", isPresented: $store.isShowingAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.alertMessage)
            }
    }

    @ViewBuilder
    private var navigation: some View {
        if #available(macOS 13, *) {
            NavigationSplitView {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
            } detail: {
                DetailRouter()
            }
        } else {
            NavigationView {
                SidebarView()
                    .frame(minWidth: 220, idealWidth: 250, maxWidth: 320)
                DetailRouter()
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if store.isDemoMode {
                Text("DEMO")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, 3)
                    .background(Color.purple, in: Capsule())
                    .help("Demo Mode is on. All data shown is simulated.")
                    .accessibilityLabel("Demo Mode on, simulated data")
            }
            if store.isCollecting {
                ProgressView()
                    .controlSize(.small)
                    .help(store.collectionLog.last ?? "Collecting")
            }
            Button {
                store.runAutomaticDiagnostics()
            } label: {
                Label("Run Diagnostics", systemImage: "stethoscope")
            }
            .disabled(store.isCollecting || store.isBenchmarking)
            .help("Run automatic diagnostics (⌘R)")
            Button {
                store.exportPDF()
            } label: {
                Label("Export Report", systemImage: "square.and.arrow.up")
            }
            .disabled(!store.canExport)
            .help("Export the inspection report as PDF (⌘E)")
        }
    }
}
