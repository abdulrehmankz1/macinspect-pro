import SwiftUI

/// A sub-page of a sidebar section, switched with a segmented control in the window toolbar.
protocol ScreenPane: Hashable, Identifiable, CaseIterable where AllCases: RandomAccessCollection {
    var title: String { get }
}

extension View {
    /// Adds a segmented pane switcher to the toolbar so each pane keeps the full detail area.
    func panePicker<Pane: ScreenPane>(_ selection: Binding<Pane>) -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: selection) {
                    ForEach(Array(Pane.allCases)) { pane in
                        Text(pane.title).tag(pane)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Section")
            }
        }
    }
}
