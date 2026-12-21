import AppKit
import Foundation

// Usage:
// swift generate_dmg_assets.swift <app_icon_png_or_icns> <out_bg_1x.png> <out_bg_2x.png> [optional_pdf_to_iconize]

// Handbuch-Bereich nur zeichnen, wenn ein PDF beigelegt wird.
let hasHandbook = CommandLine.arguments.count > 4 && FileManager.default.fileExists(atPath: CommandLine.arguments[4])

final class DMGBackgroundView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width   // 660

        // 1. Heller Grundverlauf: Finder beschriftet Icons im hellen Modus schwarz,
        //    auf dunklem Grund waeren die Namen kaum lesbar.
        let baseGrad = NSGradient(colors: [
            NSColor(srgbRed: 0.965, green: 0.955, blue: 0.940, alpha: 1.0),
            NSColor(srgbRed: 0.945, green: 0.935, blue: 0.955, alpha: 1.0),
            NSColor(srgbRed: 0.925, green: 0.920, blue: 0.950, alpha: 1.0)
        ])!
        baseGrad.draw(in: bounds, angle: 90)

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 2. Subtle Ambient Radial Glows (Warm amber left, macOS Blue right)
        func drawRadialGlow(cx: CGFloat, cy: CGFloat, radius: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat, alpha: CGFloat) {
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let colors = [
                CGColor(srgbRed: r, green: g, blue: b, alpha: alpha),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.0)
            ] as CFArray
            let locs: [CGFloat] = [0.0, 1.0]
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: locs) {
                ctx.saveGState()
                let center = CGPoint(x: cx, y: cy)
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
                ctx.restoreGState()
            }
        }

        drawRadialGlow(cx: 185, cy: 185, radius: 195, r: 0.96, g: 0.52, b: 0.12, alpha: 0.15)
        drawRadialGlow(cx: 475, cy: 185, radius: 195, r: 0.05, g: 0.52, b: 1.00, alpha: 0.15)
        drawRadialGlow(cx: 330, cy: 398, radius: 150, r: 0.45, g: 0.55, b: 0.78, alpha: 0.08)

        // 3. Header Title + v2.0 Pill + Subtitle
        let titleText = "Noodle"
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.11, green: 0.11, blue: 0.18, alpha: 1.0),
            .kern: -0.4
        ]
        let titleAttrStr = NSAttributedString(string: titleText, attributes: titleAttrs)
        let titleSize = titleAttrStr.size()

        let badgeW: CGFloat = 38
        let badgeH: CGFloat = 18
        let totalHeaderW = titleSize.width + 8 + badgeW
        let headerStartX = (w - totalHeaderW) / 2
        let titleY: CGFloat = 24

        titleAttrStr.draw(at: NSPoint(x: headerStartX, y: titleY))

        let badgeRect = NSRect(x: headerStartX + titleSize.width + 8, y: titleY + 4.5, width: badgeW, height: badgeH)
        let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 9, yRadius: 9)
        NSColor(srgbRed: 0.98, green: 0.54, blue: 0.15, alpha: 0.20).setFill()
        badgePath.fill()
        NSColor(srgbRed: 1.0, green: 0.62, blue: 0.25, alpha: 0.45).setStroke()
        badgePath.lineWidth = 1.0
        badgePath.stroke()

        let badgeStr = NSAttributedString(string: "v2.0", attributes: [
            .font: NSFont.systemFont(ofSize: 10.0, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 1.0, green: 0.72, blue: 0.38, alpha: 1.0)
        ])
        let bsz = badgeStr.size()
        badgeStr.draw(at: NSPoint(x: badgeRect.minX + (badgeW - bsz.width) / 2, y: badgeRect.minY + (badgeH - bsz.height) / 2 - 0.3))

        let subStr = NSAttributedString(string: "Ziehe die App zum Installieren in den Programme-Ordner", attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.0, alpha: 0.58)
        ])
        let subSz = subStr.size()
        subStr.draw(at: NSPoint(x: (w - subSz.width) / 2, y: 55))

        // 4. Left & Right Frosted Glass Drop Cards
        // Icon centers in Finder: {185, 178} and {475, 178} (icon size 100 -> y=128..228, label y=236..256)
        let cardW: CGFloat = 166
        let cardH: CGFloat = 176
        let cardY: CGFloat = 102

        let leftCard = NSRect(x: 185 - cardW / 2, y: cardY, width: cardW, height: cardH)
        let leftPath = NSBezierPath(roundedRect: leftCard, xRadius: 22, yRadius: 22)
        NSColor(white: 1.0, alpha: 0.55).setFill()
        leftPath.fill()
        NSColor(white: 0.0, alpha: 0.08).setStroke()
        leftPath.lineWidth = 1.0
        leftPath.stroke()

        let rightCard = NSRect(x: 475 - cardW / 2, y: cardY, width: cardW, height: cardH)
        let rightPath = NSBezierPath(roundedRect: rightCard, xRadius: 22, yRadius: 22)
        NSColor(srgbRed: 0.12, green: 0.55, blue: 1.0, alpha: 0.065).setFill()
        rightPath.fill()
        NSColor(srgbRed: 0.38, green: 0.70, blue: 1.0, alpha: 0.28).setStroke()
        rightPath.lineWidth = 1.2
        let dash: [CGFloat] = [5.0, 4.0]
        rightPath.setLineDash(dash, count: 2, phase: 0)
        rightPath.stroke()

        // 5. Center Drag Connector Pill & Glowing Chevrons
        let arrowCY: CGFloat = 182
        let arrowCX: CGFloat = 330

        // Subtle trail dots left & right of center circle
        for dx in [-44.0, -32.0, 32.0, 44.0] {
            let alpha = abs(dx) > 38 ? 0.18 : 0.34
            let dot = NSBezierPath(ovalIn: NSRect(x: arrowCX + dx - 2.5, y: arrowCY - 2.5, width: 5, height: 5))
            NSColor(white: 0.0, alpha: alpha).setFill()
            dot.fill()
        }

        let circleR: CGFloat = 21
        let circleRect = NSRect(x: arrowCX - circleR, y: arrowCY - circleR, width: circleR * 2, height: circleR * 2)
        let circlePath = NSBezierPath(ovalIn: circleRect)
        let pillGrad = NSGradient(colors: [
            NSColor(white: 1.0, alpha: 0.95),
            NSColor(white: 0.96, alpha: 0.95)
        ])!
        pillGrad.draw(in: circlePath, angle: 90)
        NSColor(white: 0.0, alpha: 0.12).setStroke()
        circlePath.lineWidth = 1.0
        circlePath.stroke()

        // Crisp Vector Right Arrow inside circle
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: arrowCX - 8, y: arrowCY))
        arrow.line(to: NSPoint(x: arrowCX + 7, y: arrowCY))
        arrow.move(to: NSPoint(x: arrowCX + 1.5, y: arrowCY - 6))
        arrow.line(to: NSPoint(x: arrowCX + 8, y: arrowCY))
        arrow.line(to: NSPoint(x: arrowCX + 1.5, y: arrowCY + 6))
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.lineWidth = 2.2
        NSColor(white: 0.0, alpha: 0.65).setStroke()
        arrow.stroke()

        // 6. Bottom Divider & Handbook Section
        guard hasHandbook else { return }
        let divY: CGFloat = 304
        let div = NSBezierPath()
        div.move(to: NSPoint(x: 76, y: divY))
        div.line(to: NSPoint(x: w - 76, y: divY))
        NSColor(white: 0.0, alpha: 0.08).setStroke()
        div.lineWidth = 1.0
        div.stroke()

        let docHeader = NSAttributedString(string: "DOKUMENTATION & SCHNELLREFERENZ", attributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: NSColor(white: 0.0, alpha: 0.45),
            .kern: 1.1
        ])
        let dhSz = docHeader.size()
        docHeader.draw(at: NSPoint(x: (w - dhSz.width) / 2, y: 315))
    }
}

func renderBackgroundPNG(scale: CGFloat, outPath: String) {
    let logicalW: CGFloat = 660
    let logicalH: CGFloat = hasHandbook ? 500 : 320
    let pxW = Int(logicalW * scale)
    let pxH = Int(logicalH * scale)

    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: logicalW, height: logicalH)

    let view = DMGBackgroundView(frame: NSRect(x: 0, y: 0, width: logicalW, height: logicalH))
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    view.displayIgnoringOpacity(view.bounds, in: ctx)
    NSGraphicsContext.restoreGraphicsState()

    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: outPath))
}

func applyDarkHandbookIcon(appIconPath: String, pdfPath: String) {
    let size: CGFloat = 512
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()

    // Document silhouette (with macOS padding around edges)
    let docRect = NSRect(x: 78, y: 36, width: 356, height: 440)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.45)
    shadow.shadowBlurRadius = 22
    shadow.shadowOffset = NSSize(width: 0, height: -8)
    shadow.set()

    let docPath = NSBezierPath(roundedRect: docRect, xRadius: 38, yRadius: 38)
    let grad = NSGradient(colors: [
        NSColor(srgbRed: 0.14, green: 0.16, blue: 0.22, alpha: 1.0),
        NSColor(srgbRed: 0.09, green: 0.10, blue: 0.14, alpha: 1.0)
    ])!
    grad.draw(in: docPath, angle: -90)

    NSShadow().set()
    NSColor(white: 1.0, alpha: 0.18).setStroke()
    docPath.lineWidth = 4
    docPath.stroke()

    // Draw mini AppIcon centered in upper half
    if let appIcon = NSImage(contentsOfFile: appIconPath) {
        let iconRect = NSRect(x: (size - 168) / 2, y: 220, width: 168, height: 168)
        appIcon.draw(in: iconRect)
    }

    // Draw "HANDBUCH" + "PDF" pill at bottom
    let label = NSAttributedString(string: "HANDBUCH", attributes: [
        .font: NSFont.systemFont(ofSize: 28, weight: .bold),
        .foregroundColor: NSColor(white: 1.0, alpha: 0.90),
        .kern: 1.8
    ])
    let lsz = label.size()
    label.draw(at: NSPoint(x: (size - lsz.width) / 2, y: 152))

    let pillW: CGFloat = 108
    let pillH: CGFloat = 42
    let pillRect = NSRect(x: (size - pillW) / 2, y: 86, width: pillW, height: pillH)
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 14, yRadius: 14)
    NSColor(srgbRed: 0.96, green: 0.50, blue: 0.10, alpha: 1.0).setFill()
    pillPath.fill()

    let pdfText = NSAttributedString(string: "PDF", attributes: [
        .font: NSFont.systemFont(ofSize: 24, weight: .heavy),
        .foregroundColor: NSColor.white,
        .kern: 1.0
    ])
    let psz = pdfText.size()
    pdfText.draw(at: NSPoint(x: pillRect.minX + (pillW - psz.width) / 2, y: pillRect.minY + (pillH - psz.height) / 2))

    img.unlockFocus()
    _ = NSWorkspace.shared.setIcon(img, forFile: pdfPath, options: [])
}

let args = CommandLine.arguments
let iconPath = args[1]
let out1x = args[2]
let out2x = args[3]

renderBackgroundPNG(scale: 1.0, outPath: out1x)
renderBackgroundPNG(scale: 2.0, outPath: out2x)

if args.count > 4 {
    let pdfPath = args[4]
    if FileManager.default.fileExists(atPath: pdfPath) {
        applyDarkHandbookIcon(appIconPath: iconPath, pdfPath: pdfPath)
    }
}
