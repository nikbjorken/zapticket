// Draws ZapTicket's artwork with Core Graphics.
//   swift draw.swift icon <out.png>             1024×1024 app icon master
//   swift draw.swift dmg  <out.png> <scale>     DMG window background (660×500 pt)
//   swift draw.swift og   <out.png>             1200×630 social preview for the landing page
import AppKit

func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    draw(ctx.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func save(_ rep: NSBitmapImageRep, _ path: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

/// Classic ticket: rounded rect with semicircle notches bitten out of both sides.
func ticketPath(_ r: CGRect, corner: CGFloat, notch: CGFloat) -> CGPath {
    let body = CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
    let left = CGPath(ellipseIn: CGRect(x: r.minX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2), transform: nil)
    let right = CGPath(ellipseIn: CGRect(x: r.maxX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2), transform: nil)
    return body.subtracting(left).subtracting(right)
}

/// Lightning bolt polygon in a unit box (0…1, y up).
let boltPoints: [CGPoint] = [
    CGPoint(x: 0.60, y: 1.00), CGPoint(x: 0.12, y: 0.43), CGPoint(x: 0.45, y: 0.43),
    CGPoint(x: 0.36, y: 0.00), CGPoint(x: 0.88, y: 0.59), CGPoint(x: 0.54, y: 0.59),
]

func boltPath(in r: CGRect) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: boltPoints.map { CGPoint(x: r.minX + $0.x * r.width, y: r.minY + $0.y * r.height) })
    p.closeSubpath()
    return p
}

func drawIcon(_ c: CGContext, size s: CGFloat) {
    // macOS icon grid: 824pt squircle centred in 1024.
    let k = s / 1024
    let tile = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185 * k, cornerHeight: 185 * k, transform: nil)

    // Drop shadow under the tile.
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 28 * k, color: color(0x000000, 0.35))
    c.addPath(tilePath); c.setFillColor(color(0x3B2A8F)); c.fillPath()
    c.restoreGState()

    // Background gradient: indigo → violet.
    c.saveGState()
    c.addPath(tilePath); c.clip()
    c.drawLinearGradient(gradient([color(0x6E5BFF), color(0x4B2FD1), color(0x2A1A7A)]),
                         start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])
    // Soft top highlight.
    c.drawRadialGradient(gradient([color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)]),
                         startCenter: CGPoint(x: tile.midX, y: tile.maxY), startRadius: 0,
                         endCenter: CGPoint(x: tile.midX, y: tile.maxY), endRadius: 620 * k, options: [])
    c.restoreGState()

    // Ticket, tilted.
    c.saveGState()
    c.translateBy(x: tile.midX, y: tile.midY - 10 * k)
    c.rotate(by: 12 * .pi / 180)
    let ticket = CGRect(x: -300 * k, y: -175 * k, width: 600 * k, height: 350 * k)
    let tPath = ticketPath(ticket, corner: 44 * k, notch: 52 * k)

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -18 * k), blur: 40 * k, color: color(0x12083F, 0.55))
    c.addPath(tPath); c.setFillColor(color(0xFFFFFF)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tPath); c.clip()
    c.drawLinearGradient(gradient([color(0xFFFFFF), color(0xE9E6FF)]),
                         start: CGPoint(x: 0, y: ticket.maxY), end: CGPoint(x: 0, y: ticket.minY), options: [])
    // Perforation on the stub side.
    c.setStrokeColor(color(0x4B2FD1, 0.35)); c.setLineWidth(10 * k); c.setLineCap(.round)
    c.setLineDash(phase: 0, lengths: [1, 30 * k])
    c.move(to: CGPoint(x: 150 * k, y: ticket.minY + 40 * k)); c.addLine(to: CGPoint(x: 150 * k, y: ticket.maxY - 40 * k))
    c.strokePath()
    c.setLineDash(phase: 0, lengths: [])
    // "Text" lines on the main part.
    c.setFillColor(color(0x4B2FD1, 0.18))
    for (i, w) in [300.0, 220.0, 260.0].enumerated() {
        let y = ticket.maxY - (95 + Double(i) * 70) * k
        c.addPath(CGPath(roundedRect: CGRect(x: ticket.minX + 70 * k, y: y - 16 * k, width: w * k * 0.82, height: 32 * k),
                         cornerWidth: 16 * k, cornerHeight: 16 * k, transform: nil))
    }
    c.fillPath()
    c.restoreGState()
    c.restoreGState()

    // Bolt over the ticket's stub.
    let boltRect = CGRect(x: 520 * k, y: 300 * k, width: 330 * k, height: 470 * k)
    let bolt = boltPath(in: boltRect)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -14 * k), blur: 30 * k, color: color(0x5A2A00, 0.5))
    c.addPath(bolt); c.setFillColor(color(0xFFB21E)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(bolt); c.clip()
    c.drawLinearGradient(gradient([color(0xFFE45C), color(0xFFB21E), color(0xFF7A00)]),
                         start: CGPoint(x: boltRect.minX, y: boltRect.maxY), end: CGPoint(x: boltRect.maxX, y: boltRect.minY), options: [])
    c.restoreGState()
    c.addPath(bolt); c.setStrokeColor(color(0xFFFFFF, 0.9)); c.setLineWidth(14 * k); c.setLineJoin(.round); c.strokePath()
}

func drawDMG(_ c: CGContext, scale k: CGFloat) {
    let w = 660 * k, h = 500 * k
    c.drawLinearGradient(gradient([color(0xF7F6FF), color(0xE7E3FF)]),
                         start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
    c.drawRadialGradient(gradient([color(0x6E5BFF, 0.10), color(0x6E5BFF, 0)]),
                         startCenter: CGPoint(x: w / 2, y: h * 0.45), startRadius: 0,
                         endCenter: CGPoint(x: w / 2, y: h * 0.45), endRadius: 320 * k, options: [])

    // Arrow between the icons (100 pt icons centred at x=170 and x=490, y=180 from top).
    let y = h - 180 * k
    let from = CGPoint(x: 248 * k, y: y + 6 * k), to = CGPoint(x: 410 * k, y: y + 6 * k)
    let control = CGPoint(x: (from.x + to.x) / 2, y: y + 46 * k)
    let violet = color(0x5B43E8, 0.9)
    c.setLineCap(.round); c.setLineJoin(.round)
    c.setStrokeColor(violet); c.setLineWidth(6 * k)
    c.move(to: from); c.addQuadCurve(to: to, control: control); c.strokePath()
    // Chevron head along the curve's end tangent.
    let dx = to.x - control.x, dy = to.y - control.y
    let len = (dx * dx + dy * dy).squareRoot()
    let ux = dx / len, uy = dy / len          // direction of travel
    let px = -uy, py = ux                       // perpendicular
    let back = 20 * k, spread = 14 * k
    c.move(to: CGPoint(x: to.x - ux * back + px * spread, y: to.y - uy * back + py * spread))
    c.addLine(to: to)
    c.addLine(to: CGPoint(x: to.x - ux * back - px * spread, y: to.y - uy * back - py * spread))
    c.strokePath()

    // Captions.
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, hex: UInt32, alpha: CGFloat, y: CGFloat) {
        let attr = NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size * k, weight: weight),
            .foregroundColor: NSColor(cgColor: color(hex, alpha))!,
        ])
        let sz = attr.size()
        attr.draw(at: CGPoint(x: (w - sz.width) / 2, y: h - y * k - sz.height / 2))
    }
    text("Install ZapTicket", size: 22, weight: .semibold, hex: 0x1F1450, alpha: 0.9, y: 52)
    text("Drag the app onto the Applications folder", size: 13, weight: .regular, hex: 0x1F1450, alpha: 0.55, y: 82)
    text("Then press Left ⇧ + Right ⇧ to start", size: 12, weight: .medium, hex: 0x4B2FD1, alpha: 0.75, y: 292)
    // Divider above the "Blocked by macOS?" read-me (centred at y=390).
    c.setStrokeColor(color(0x1F1450, 0.10)); c.setLineWidth(1 * k)
    c.move(to: CGPoint(x: 230 * k, y: h - 325 * k)); c.addLine(to: CGPoint(x: 430 * k, y: h - 325 * k)); c.strokePath()
}

func drawOG(_ c: CGContext) {
    let w: CGFloat = 1200, h: CGFloat = 630
    c.drawLinearGradient(gradient([color(0x241465), color(0x0F0A2C), color(0x07050F)]),
                         start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    c.drawRadialGradient(gradient([color(0x6E5BFF, 0.75), color(0x6E5BFF, 0)]),
                         startCenter: CGPoint(x: 220, y: 470), startRadius: 0,
                         endCenter: CGPoint(x: 220, y: 470), endRadius: 520, options: [])
    c.drawRadialGradient(gradient([color(0xFF8C14, 0.40), color(0xFF8C14, 0)]),
                         startCenter: CGPoint(x: 1080, y: 80), startRadius: 0,
                         endCenter: CGPoint(x: 1080, y: 80), endRadius: 460, options: [])

    // App icon on the left.
    c.saveGState()
    c.translateBy(x: 40, y: 135)
    c.scaleBy(x: 360.0 / 1024, y: 360.0 / 1024)
    drawIcon(c, size: 1024)
    c.restoreGState()

    func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ hex: UInt32, _ alpha: CGFloat, x: CGFloat, y: CGFloat, kern: CGFloat = 0) {
        NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(cgColor: color(hex, alpha))!,
            .kern: kern,
        ]).draw(at: CGPoint(x: x, y: y))
    }
    text("A TINY MAC LAUNCHER FOR YOUTRACK", 20, .semibold, 0xF4F1FF, 0.62, x: 450, y: 470, kern: 3)
    text("Two Shift keys.", 84, .heavy, 0xF4F1FF, 1, x: 444, y: 360, kern: -3.5)
    text("Every ticket.", 84, .heavy, 0xFFB21E, 1, x: 444, y: 262, kern: -3.5)

    // Key caps: left ⇧ + right ⇧
    func cap(_ label: String, side: String, x: CGFloat) -> CGFloat {
        let rect = CGRect(x: x, y: 150, width: 150, height: 66)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -4), blur: 0, color: color(0x000000, 0.45))
        c.addPath(CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil))
        c.setFillColor(color(0xFFFFFF, 0.12)); c.fillPath()
        c.restoreGState()
        c.addPath(CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil))
        c.setStrokeColor(color(0xFFFFFF, 0.22)); c.setLineWidth(1.5); c.strokePath()
        text(side, 18, .medium, 0xF4F1FF, 0.6, x: x + 22, y: 172)
        text(label, 32, .semibold, 0xFFFFFF, 1, x: x + 92, y: 162)
        return rect.maxX
    }
    let afterLeft = cap("⇧", side: "left", x: 450)
    text("+", 34, .semibold, 0xF4F1FF, 0.5, x: afterLeft + 16, y: 162)
    _ = cap("⇧", side: "right", x: afterLeft + 52)
    text("Free · open source · macOS 14+", 22, .medium, 0xF4F1FF, 0.62, x: 450, y: 86)
}

let args = CommandLine.arguments
switch args[1] {
case "icon":
    save(bitmap(1024, 1024) { drawIcon($0, size: 1024) }, args[2])
case "og":
    save(bitmap(1200, 630) { drawOG($0) }, args[2])
case "dmg":
    let k = CGFloat(Double(args[3]) ?? 1)
    save(bitmap(Int(660 * k), Int(500 * k)) { drawDMG($0, scale: k) }, args[2])
default:
    fatalError("usage: draw.swift icon|dmg <out> [scale]")
}
