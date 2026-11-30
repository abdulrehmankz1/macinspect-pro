import CoreGraphics
import CoreText
import Foundation

/// RGB color value that converts to CGColor on demand (keeps statics Sendable).
struct PDFColor: Sendable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    var alpha: CGFloat = 1

    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    func withAlpha(_ value: CGFloat) -> PDFColor { PDFColor(red: red, green: green, blue: blue, alpha: value) }

    static let ink = PDFColor(red: 0.11, green: 0.12, blue: 0.15)
    static let secondary = PDFColor(red: 0.36, green: 0.38, blue: 0.43)
    static let hairline = PDFColor(red: 0.85, green: 0.86, blue: 0.89)
    static let tableHeader = PDFColor(red: 0.94, green: 0.95, blue: 0.97)
    static let brand = PDFColor(red: 0.07, green: 0.12, blue: 0.24)
    static let white = PDFColor(red: 1, green: 1, blue: 1)
    static let success = PDFColor(red: 0.13, green: 0.59, blue: 0.29)
    static let caution = PDFColor(red: 0.93, green: 0.52, blue: 0.0)
    static let danger = PDFColor(red: 0.82, green: 0.17, blue: 0.15)
    static let info = PDFColor(red: 0.0, green: 0.44, blue: 0.84)
    static let neutral = PDFColor(red: 0.56, green: 0.57, blue: 0.60)
    /// Amber for unreadable checks: distinct from warning orange and neutral gray.
    static let unreadable = PDFColor(red: 0.76, green: 0.60, blue: 0.0)

    static func status(_ status: TestStatus) -> PDFColor {
        switch status {
        case .pass: .success
        case .warning: .caution
        case .fail: .danger
        case .unknown: .unreadable
        case .notTested, .notSupported: .neutral
        }
    }

    /// A+/A green, B blue, C/D orange, F red, Incomplete gray.
    static func grade(_ grade: InspectionGrade) -> PDFColor {
        switch grade {
        case .aPlus, .a: .success
        case .b: .info
        case .c, .d: .caution
        case .f: .danger
        case .incomplete: .neutral
        }
    }

    static func recommendation(_ recommendation: PurchaseRecommendation) -> PDFColor {
        switch recommendation {
        case .goodToConsider: .success
        case .buyAfterVerification: .info
        case .negotiatePrice: .caution
        case .doNotBuyYet: .danger
        }
    }
}

enum PDFFont {
    static func regular(_ size: CGFloat) -> CTFont { CTFontCreateWithName("Helvetica" as CFString, size, nil) }
    static func bold(_ size: CGFloat) -> CTFont { CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil) }
}

/// Top-down page layout on a CoreGraphics PDF context with automatic pagination, header, footer and watermark.
final class PDFCanvas {
    static let pageSize = CGSize(width: 612, height: 792)
    let margin: CGFloat = 54
    let context: CGContext
    let totalPages: Int?
    let isSimulated: Bool
    let runningTitle: String
    private(set) var pageNumber = 0
    var cursor: CGFloat = 0

    init(context: CGContext, totalPages: Int?, isSimulated: Bool, runningTitle: String) {
        self.context = context
        self.totalPages = totalPages
        self.isSimulated = isSimulated
        self.runningTitle = runningTitle
    }

    var pageWidth: CGFloat { Self.pageSize.width }
    var pageHeight: CGFloat { Self.pageSize.height }
    var contentWidth: CGFloat { pageWidth - margin * 2 }
    var contentTop: CGFloat { pageNumber <= 1 ? margin - 14 : margin + 10 }
    var bottomLimit: CGFloat { pageHeight - margin - 6 }
    var remaining: CGFloat { bottomLimit - cursor }

    // MARK: - Pages

    func beginPage() {
        if pageNumber > 0 { context.endPDFPage() }
        context.beginPDFPage(nil)
        pageNumber += 1
        context.textMatrix = .identity
        if isSimulated { drawWatermark(); drawSimulatedStrip() }
        if pageNumber > 1 { drawRunningHeader() }
        drawFooter()
        cursor = contentTop
    }

    func finish() {
        if pageNumber > 0 { context.endPDFPage() }
        context.closePDF()
    }

    func ensureSpace(_ height: CGFloat) {
        if cursor + height > bottomLimit { beginPage() }
    }

    // MARK: - Text primitives

    func attributed(_ text: String, font: CTFont, color: PDFColor = .ink) -> NSMutableAttributedString {
        NSMutableAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ])
    }

    func measure(_ string: NSAttributedString, width: CGFloat) -> CGFloat {
        let framesetter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter, CFRange(location: 0, length: 0), nil, CGSize(width: width, height: 100_000), nil
        )
        return ceil(size.height)
    }

    /// Draws text whose top edge sits at `top` (distance from the page top).
    func draw(_ string: NSAttributedString, x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) {
        let framesetter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
        let rect = CGRect(x: x, y: pageHeight - top - height - 2, width: width, height: height + 2)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil)
        CTFrameDraw(frame, context)
    }

    /// Lays out text across as many pages as needed using CTFramesetter visible ranges.
    func flow(_ string: NSAttributedString, x: CGFloat? = nil, width: CGFloat? = nil, spacingAfter: CGFloat = 6) {
        let left = x ?? margin
        let columnWidth = width ?? contentWidth
        let framesetter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
        var location = 0
        while location < string.length {
            let needed = ceil(CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter, CFRange(location: location, length: 0), nil, CGSize(width: columnWidth, height: 100_000), nil
            ).height)
            if needed <= remaining {
                let rect = CGRect(x: left, y: pageHeight - cursor - needed - 2, width: columnWidth, height: needed + 2)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), CGPath(rect: rect, transform: nil), nil)
                CTFrameDraw(frame, context)
                cursor += needed
                break
            }
            let rect = CGRect(x: left, y: pageHeight - bottomLimit, width: columnWidth, height: max(remaining, 0))
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), CGPath(rect: rect, transform: nil), nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length == 0 {
                if cursor <= contentTop { break }
                beginPage()
                continue
            }
            CTFrameDraw(frame, context)
            location += visible.length
            beginPage()
        }
        cursor += spacingAfter
    }

    func lineWidth(_ string: NSAttributedString) -> CGFloat {
        let line = CTLineCreateWithAttributedString(string as CFAttributedString)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Single-line text with its baseline at `baseline` (distance from the page top).
    func drawLine(_ string: NSAttributedString, x: CGFloat, baseline: CGFloat) {
        let line = CTLineCreateWithAttributedString(string as CFAttributedString)
        context.textPosition = CGPoint(x: x, y: pageHeight - baseline)
        CTLineDraw(line, context)
    }

    // MARK: - Shapes

    func fill(_ rect: CGRect, color: PDFColor, radius: CGFloat = 0) {
        let flipped = CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height)
        context.saveGState()
        context.setFillColor(color.cgColor)
        let corner = min(radius, rect.width / 2, rect.height / 2)
        if corner > 0 {
            context.addPath(CGPath(roundedRect: flipped, cornerWidth: corner, cornerHeight: corner, transform: nil))
            context.fillPath()
        } else {
            context.fill(flipped)
        }
        context.restoreGState()
    }

    func rule(at top: CGFloat, color: PDFColor = .hairline, width: CGFloat = 0.75) {
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.move(to: CGPoint(x: margin, y: pageHeight - top))
        context.addLine(to: CGPoint(x: pageWidth - margin, y: pageHeight - top))
        context.strokePath()
        context.restoreGState()
    }

    /// Rounded status pill; returns its width.
    @discardableResult
    func badge(_ text: String, color: PDFColor, x: CGFloat, top: CGFloat, fontSize: CGFloat = 7.5, minWidth: CGFloat = 0) -> CGFloat {
        let label = attributed(text, font: PDFFont.bold(fontSize), color: .white)
        let height = fontSize + 7
        let width = max(minWidth, lineWidth(label) + 12)
        fill(CGRect(x: x, y: top, width: width, height: height), color: color, radius: height / 2)
        drawLine(label, x: x + (width - lineWidth(label)) / 2, baseline: top + height - 4.5 - (fontSize - 7.5) * 0.3)
        return width
    }

    // MARK: - Page decorations

    private func drawWatermark() {
        let text = attributed("SIMULATED DATA", font: PDFFont.bold(78), color: PDFColor.danger.withAlpha(0.10))
        let width = lineWidth(text)
        context.saveGState()
        context.translateBy(x: pageWidth / 2, y: pageHeight / 2)
        context.rotate(by: .pi / 4)
        context.textPosition = CGPoint(x: -width / 2, y: -26)
        CTLineDraw(CTLineCreateWithAttributedString(text as CFAttributedString), context)
        context.restoreGState()
    }

    private func drawSimulatedStrip() {
        fill(CGRect(x: 0, y: 0, width: pageWidth, height: 18), color: .danger)
        let text = attributed("SIMULATED DATA — DEMO REPORT, NOT A REAL INSPECTION", font: PDFFont.bold(8), color: .white)
        drawLine(text, x: (pageWidth - lineWidth(text)) / 2, baseline: 12.5)
    }

    private func drawRunningHeader() {
        let text = attributed("MacInspect Pro  ·  \(runningTitle)", font: PDFFont.regular(8), color: .secondary)
        drawLine(text, x: margin, baseline: margin - 10)
        rule(at: margin - 4)
    }

    private func drawFooter() {
        let pageText = totalPages.map { "Page \(pageNumber) of \($0)" } ?? "Page \(pageNumber)"
        let left = attributed("MacInspect Pro inspection report — generated locally, nothing uploaded", font: PDFFont.regular(7.5), color: .secondary)
        let right = attributed(pageText, font: PDFFont.regular(7.5), color: .secondary)
        let baseline = pageHeight - margin / 2 - 4
        rule(at: baseline - 12)
        drawLine(left, x: margin, baseline: baseline)
        drawLine(right, x: pageWidth - margin - lineWidth(right), baseline: baseline)
    }
}
