import AppKit
import CoreGraphics

public enum DisplayProbe {
    /// Captures connected screens. NSScreen is main-actor only.
    @MainActor
    public static func screens() -> [ScreenFacts] {
        var facts: [ScreenFacts] = []
        for screen in NSScreen.screens {
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let displayID = number.map { CGDirectDisplayID($0.uint32Value) }
            var width: Int?
            var height: Int?
            if let displayID, let mode = CGDisplayCopyDisplayMode(displayID) {
                width = mode.pixelWidth
                height = mode.pixelHeight
            }
            let maxFPS = screen.maximumFramesPerSecond
            facts.append(ScreenFacts(
                name: screen.localizedName,
                isBuiltIn: displayID.map { CGDisplayIsBuiltin($0) != 0 },
                pixelWidth: width,
                pixelHeight: height,
                maximumRefreshRateHz: maxFPS > 0 ? Double(maxFPS) : nil,
                supportsEDR: screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.0
            ))
        }
        return facts
    }
}
