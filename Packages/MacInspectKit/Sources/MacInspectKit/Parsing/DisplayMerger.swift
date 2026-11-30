import Foundation

/// Live NSScreen facts, captured on the main actor.
public struct ScreenFacts: Sendable, Hashable {
    public var name: String
    public var isBuiltIn: Bool?
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var maximumRefreshRateHz: Double?
    public var supportsEDR: Bool?

    public init(
        name: String, isBuiltIn: Bool? = nil, pixelWidth: Int? = nil, pixelHeight: Int? = nil,
        maximumRefreshRateHz: Double? = nil, supportsEDR: Bool? = nil
    ) {
        self.name = name; self.isBuiltIn = isBuiltIn; self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight
        self.maximumRefreshRateHz = maximumRefreshRateHz; self.supportsEDR = supportsEDR
    }
}

public enum DisplayMerger {
    /// Prefers system_profiler panel facts and fills gaps (refresh, EDR) from NSScreen; unmatched screens are appended.
    public static func merge(profiler: [DisplayInfo], screens: [ScreenFacts]) -> [DisplayInfo] {
        var remaining = screens
        var merged: [DisplayInfo] = []
        for display in profiler {
            var result = display
            let index = remaining.firstIndex { $0.name == display.name }
                ?? (display.isBuiltIn ? remaining.firstIndex { $0.isBuiltIn == true } : nil)
            if let index {
                let screen = remaining.remove(at: index)
                if let screenRate = screen.maximumRefreshRateHz {
                    result.refreshRateHz = Swift.max(result.refreshRateHz ?? 0, screenRate)
                }
                result.supportsEDR = result.supportsEDR ?? screen.supportsEDR
                if result.pixelWidth == nil || result.pixelHeight == nil {
                    result.pixelWidth = screen.pixelWidth
                    result.pixelHeight = screen.pixelHeight
                }
            }
            merged.append(result)
        }
        for screen in remaining {
            merged.append(DisplayInfo(
                name: screen.name, isBuiltIn: screen.isBuiltIn ?? false, pixelWidth: screen.pixelWidth,
                pixelHeight: screen.pixelHeight, refreshRateHz: screen.maximumRefreshRateHz, supportsEDR: screen.supportsEDR
            ))
        }
        return merged
    }
}
