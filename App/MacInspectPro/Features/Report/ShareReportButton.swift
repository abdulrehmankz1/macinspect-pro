import SwiftUI

/// Opens the system share picker for the PDF report, anchored to the button itself.
struct ShareReportButton: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var anchor = AnchorViewHolder()

    var body: some View {
        Button {
            store.shareReport(from: anchor.view)
        } label: {
            Label("Share…", systemImage: "square.and.arrow.up")
        }
        .background(AnchorViewReader(holder: anchor))
        .disabled(!store.canExport)
        .help("Share the PDF report using AirDrop, Mail or Messages. The file is created locally.")
    }
}
