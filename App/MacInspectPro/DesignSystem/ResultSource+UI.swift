import SwiftUI
import MacInspectKit

extension ResultSource {
    var uiTitle: String {
        switch self {
        case .automatic: "Automatic"
        case .manual: "Inspector"
        case .benchmark: "Benchmark"
        }
    }

    var uiSymbol: String {
        switch self {
        case .automatic: "gearshape.2"
        case .manual: "person.fill.checkmark"
        case .benchmark: "speedometer"
        }
    }
}
