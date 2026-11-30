import SwiftUI
import MacInspectKit

/// Hosts the keyboard and trackpad interactive pages; each page brings its own banner and layout.
struct KeyboardTrackpadView: View {
    @State private var pane: Pane = .keyboard

    enum Pane: String, CaseIterable, Identifiable, ScreenPane {
        case keyboard, trackpad
        var id: String { rawValue }
        var title: String { self == .keyboard ? "Keyboard" : "Trackpad" }
    }

    var body: some View {
        Group {
            switch pane {
            case .keyboard: KeyboardTestView()
            case .trackpad: TrackpadTestView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: pane)
        .panePicker($pane)
        .navigationTitle("Keyboard & Trackpad")
    }
}
