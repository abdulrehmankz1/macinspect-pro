import AppKit
import SwiftUI

enum TrackpadGesture: String, CaseIterable, Identifiable, Sendable {
    case click, doubleClick, rightClick, scrollVertical, scrollHorizontal, momentumScroll, pinch, rotate, smartZoom, swipe, forceClick

    var id: String { rawValue }

    var title: String {
        switch self {
        case .click: "Click"
        case .doubleClick: "Double-click"
        case .rightClick: "Secondary (two-finger) click"
        case .scrollVertical: "Two-finger scroll, vertical"
        case .scrollHorizontal: "Two-finger scroll, horizontal"
        case .momentumScroll: "Momentum (inertial) scrolling"
        case .pinch: "Pinch to zoom"
        case .rotate: "Rotate"
        case .smartZoom: "Smart zoom (two-finger double-tap)"
        case .swipe: "Swipe (if enabled in Settings)"
        case .forceClick: "Force click (second stage)"
        }
    }
}

/// Collects trackpad evidence: surface coverage, gestures, pointer targets and pressure stages.
@MainActor
final class TrackpadTestModel: ObservableObject {
    static let columns = 10
    static let rows = 6
    static let coverageRequirement = 0.9
    /// Pointer targets in normalized view coordinates (origin top-left).
    static let targets: [CGPoint] = [
        CGPoint(x: 0.08, y: 0.12), CGPoint(x: 0.92, y: 0.12), CGPoint(x: 0.5, y: 0.5),
        CGPoint(x: 0.08, y: 0.88), CGPoint(x: 0.92, y: 0.88)
    ]

    @Published private(set) var cellHits = [Int](repeating: 0, count: 60)
    @Published private(set) var detected: Set<TrackpadGesture> = []
    @Published private(set) var liveTouches: [CGPoint] = []
    @Published private(set) var maxSimultaneousTouches = 0
    @Published private(set) var targetsHit = 0
    @Published private(set) var maxPressureStage = 0

    var coveredCells: Int { cellHits.filter { $0 > 0 }.count }
    var coverage: Double { Double(coveredCells) / Double(cellHits.count) }

    /// Touch positions are normalized trackpad coordinates (origin bottom-left).
    func registerTouches(_ positions: [CGPoint]) {
        liveTouches = positions
        maxSimultaneousTouches = max(maxSimultaneousTouches, positions.count)
        for position in positions {
            let column = min(Self.columns - 1, max(0, Int(position.x * CGFloat(Self.columns))))
            let row = min(Self.rows - 1, max(0, Int(position.y * CGFloat(Self.rows))))
            cellHits[row * Self.columns + column] += 1
        }
    }

    /// Pointer location normalized to the test surface (origin top-left).
    func registerPointer(_ location: CGPoint, surfaceSize: CGSize) {
        guard targetsHit < Self.targets.count, surfaceSize.width > 0, surfaceSize.height > 0 else { return }
        let target = Self.targets[targetsHit]
        let dx = (location.x - target.x) * surfaceSize.width
        let dy = (location.y - target.y) * surfaceSize.height
        if (dx * dx + dy * dy).squareRoot() <= TrackpadSurfaceNSView.targetRadius {
            targetsHit += 1
        }
    }

    func register(_ gesture: TrackpadGesture) {
        if !detected.contains(gesture) { detected.insert(gesture) }
    }

    func registerPressure(stage: Int) {
        if stage > maxPressureStage { maxPressureStage = stage }
        if stage >= 2 { register(.forceClick) }
    }

    func reset() {
        cellHits = [Int](repeating: 0, count: Self.columns * Self.rows)
        detected.removeAll()
        liveTouches.removeAll()
        maxSimultaneousTouches = 0
        targetsHit = 0
        maxPressureStage = 0
    }
}

/// NSView that receives raw touches, clicks, scrolls, gestures and pressure events.
final class TrackpadSurfaceNSView: NSView {
    static let targetRadius: CGFloat = 22

    private let model: TrackpadTestModel
    private var trackingArea: NSTrackingArea?

    init(model: TrackpadTestModel) {
        self.model = model
        super.init(frame: .zero)
        allowedTouchTypes = [.indirect]
        wantsRestingTouches = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // MARK: Touches

    override func touchesBegan(with event: NSEvent) { updateTouches(event) }
    override func touchesMoved(with event: NSEvent) { updateTouches(event) }
    override func touchesEnded(with event: NSEvent) { updateTouches(event) }
    override func touchesCancelled(with event: NSEvent) { updateTouches(event) }

    private func updateTouches(_ event: NSEvent) {
        let touches = event.touches(matching: .touching, in: self)
        model.registerTouches(touches.map { $0.normalizedPosition })
        needsDisplay = true
    }

    // MARK: Pointer and clicks

    override func mouseMoved(with event: NSEvent) { trackPointer(event) }
    override func mouseDragged(with event: NSEvent) { trackPointer(event) }

    private func trackPointer(_ event: NSEvent) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        model.registerPointer(CGPoint(x: point.x / bounds.width, y: point.y / bounds.height), surfaceSize: bounds.size)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.modifierFlags.contains(.control) { return }
        model.register(event.clickCount >= 2 ? .doubleClick : .click)
    }

    override func rightMouseDown(with event: NSEvent) {
        model.register(.rightClick)
    }

    override func pressureChange(with event: NSEvent) {
        model.registerPressure(stage: event.stage)
    }

    // MARK: Scroll and gestures

    override func scrollWheel(with event: NSEvent) {
        guard event.hasPreciseScrollingDeltas else { return }
        if abs(event.scrollingDeltaY) > 0.5 { model.register(.scrollVertical) }
        if abs(event.scrollingDeltaX) > 0.5 { model.register(.scrollHorizontal) }
        if !event.momentumPhase.isEmpty { model.register(.momentumScroll) }
    }

    override func magnify(with event: NSEvent) { model.register(.pinch) }
    override func rotate(with event: NSEvent) { model.register(.rotate) }
    override func swipe(with event: NSEvent) { model.register(.swipe) }
    override func smartMagnify(with event: NSEvent) { model.register(.smartZoom) }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        bounds.fill()

        for (index, target) in TrackpadTestModel.targets.enumerated() {
            let center = CGPoint(x: target.x * bounds.width, y: target.y * bounds.height)
            let radius = Self.targetRadius
            let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            if index < model.targetsHit {
                NSColor.systemGreen.withAlphaComponent(0.55).setFill()
                path.fill()
            } else if index == model.targetsHit {
                NSColor.controlAccentColor.withAlphaComponent(0.15).setFill()
                path.fill()
                NSColor.controlAccentColor.setStroke()
                path.lineWidth = 3
                path.stroke()
            } else {
                NSColor.tertiaryLabelColor.setStroke()
                path.lineWidth = 1
                path.stroke()
            }
            let label = NSAttributedString(string: "\(index + 1)", attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ])
            let size = label.size()
            label.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
        }

        NSColor.systemOrange.withAlphaComponent(0.75).setFill()
        for touch in model.liveTouches {
            let point = CGPoint(x: touch.x * bounds.width, y: (1 - touch.y) * bounds.height)
            NSBezierPath(ovalIn: NSRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)).fill()
        }
    }
}

struct TrackpadTestSurface: NSViewRepresentable {
    @ObservedObject var model: TrackpadTestModel

    func makeNSView(context: Context) -> TrackpadSurfaceNSView {
        TrackpadSurfaceNSView(model: model)
    }

    func updateNSView(_ nsView: TrackpadSurfaceNSView, context: Context) {
        nsView.needsDisplay = true
    }
}
