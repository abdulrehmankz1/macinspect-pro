import SwiftUI

/// "Inspection" menu with the main keyboard shortcuts.
struct InspectionCommands: Commands {
    @ObservedObject var store: InspectionStore

    var body: some Commands {
        CommandMenu("Inspection") {
            Button("Run Automatic Diagnostics") { store.runAutomaticDiagnostics() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(store.isCollecting || store.isBenchmarking)
            Button("Run All Benchmarks") { store.runAllBenchmarks() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(store.isCollecting || store.isBenchmarking)
            Divider()
            Button("Export Report…") { store.exportPDF() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(!store.canExport)
            Divider()
            Toggle("Demo Mode", isOn: $store.isDemoMode)
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Guided Inspection") { store.selection = .guided }
                .keyboardShortcut("g", modifiers: [.command, .shift])
        }
    }
}
