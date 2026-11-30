import AppKit
import SwiftUI

/// Holds a reference to an AppKit view so AppKit popovers (share picker) can anchor to SwiftUI content.
@MainActor
final class AnchorViewHolder {
    weak var view: NSView?
}

/// Invisible view that registers itself with an `AnchorViewHolder`; use as a `.background`.
struct AnchorViewReader: NSViewRepresentable {
    let holder: AnchorViewHolder

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        holder.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        holder.view = nsView
    }
}
