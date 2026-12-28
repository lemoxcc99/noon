// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

// Use the same point coordinates as image_settings() in release.py.
// Finder draws both icons and their localized names on top of this artwork.
let width = 540
let height = 338
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let mark = NSImage(contentsOfFile: "assets/brand/noon/noon.png")!
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let channels = [hex >> 16, (hex >> 8) & 255, hex & 255].map { CGFloat($0) / 255 }
    return CGColor(colorSpace: space, components: channels + [alpha])!
}

func gradient(_ colors: [CGColor], _ stops: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
}

func drawBackground(_ context: CGContext) {
    func glow(_ x: CGFloat, _ y: CGFloat, _ radiusX: CGFloat, _ radiusY: CGFloat, _ color: Int, _ opacity: CGFloat) {
        context.saveGState()
        context.translateBy(x: x, y: y)
        context.scaleBy(x: radiusX, y: radiusY)
        let fade = gradient([rgb(color, opacity), rgb(color, opacity * 0.35), rgb(color, 0)])
        context.drawRadialGradient(fade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        context.restoreGState()
    }

    let sky = gradient([rgb(0x0d1424), rgb(0x0b1830), rgb(0x070c19)], [0, 0.53, 1])
    context.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: height), options: [])
    glow(280, 0, 264, 205, 0x3654a5, 0.26)
    glow(11, 160, 200, 184, 0x0f70c7, 0.48)
    glow(138, 179, 145, 120, 0x1789df, 0.24)
    glow(433, 162, 154, 178, 0x255dff, 0.48)
    glow(530, 110, 112, 182, 0x7159ff, 0.32)
    glow(282, 177, 211, 138, 0x17416f, 0.28)

    let ribbon = gradient([
        rgb(0x49bfff, 0.76), rgb(0x35e5ff, 0.95), rgb(0x5dbeff, 0.26), rgb(0x5478ff, 0.13),
        rgb(0x4f9aff, 0.43), rgb(0x667eff), rgb(0xb4bbff, 0.87)
    ], [0, 0.18, 0.39, 0.49, 0.63, 0.79, 1])
    for index in 0...31 {
        let t = CGFloat(index) / 31
        context.saveGState()
        context.setLineWidth(0.68)
        context.move(to: CGPoint(x: -10, y: 121 + 120 * t))
        context.addCurve(to: CGPoint(x: 270, y: 185), control1: CGPoint(x: 98, y: 70 + 90 * t),
                         control2: CGPoint(x: 105, y: 271 - 134 * t))
        context.addCurve(to: CGPoint(x: 552, y: 92 + 124 * t), control1: CGPoint(x: 413, y: 115 + 113 * t),
                         control2: CGPoint(x: 439, y: 35 + 236 * t))
        context.setAlpha((1 - 0.68 * t) * 0.76)
        context.replacePathWithStrokedPath()
        context.clip()
        context.drawLinearGradient(ribbon, start: .zero, end: CGPoint(x: width, y: 0), options: [])
        context.restoreGState()
    }
    glow(273, 174, 90, 96, 0x122950, 0.84)

    // With a custom image Finder uses dark label text even in dark appearance.
    let backing = gradient([rgb(0xeff6ff, 0.96), rgb(0xd2e2fa, 0.91)])
    for (center, span) in [(135.0, 84.0), (405.0, 112.0)] {
        let rect = CGRect(x: center - span / 2, y: 251.5, width: span, height: 24)
        context.saveGState()
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 7, cornerHeight: 7, transform: nil))
        context.clip()
        context.drawLinearGradient(backing, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
        context.restoreGState()
    }

    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(4)
    context.setStrokeColor(rgb(0xf7fcff))
    context.addLines(between: [CGPoint(x: 256, y: 185), CGPoint(x: 283, y: 185)])
    context.addLines(between: [CGPoint(x: 272.5, y: 174.5), CGPoint(x: 283, y: 185), CGPoint(x: 272.5, y: 195.5)])
    context.strokePath()
}

func render(scale: Int) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    graphics.imageInterpolation = .high
    let context = graphics.cgContext
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    context.saveGState()
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    drawBackground(context)
    context.restoreGState()

    let word = NSAttributedString(string: "Noon", attributes: [
        .font: NSFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: NSColor.white, .kern: -0.8
    ])
    let x = round((CGFloat(width) - word.size().width - 39) / 2)
    let y = CGFloat(height) - 59
    word.draw(at: CGPoint(x: x + 39, y: y - word.size().height / 2 + 1))
    let box = NSRect(x: x - 4, y: y - 18, width: 36, height: 36)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    mark.draw(in: box)
    NSColor.white.setFill()
    box.fill(using: .sourceIn)
    context.endTransparencyLayer()

    bitmap.size = NSSize(width: width, height: height)
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
}

try render(scale: 1)
try render(scale: 2)
