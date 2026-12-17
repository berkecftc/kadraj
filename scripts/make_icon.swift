// Draws the Kadraj app icon (1024×1024 PNG).
// Usage: swift scripts/make_icon.swift <output.png>
import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("context")
}

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

// Base squircle (macOS icon grid: 824pt tile with 100pt margins)
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x000000, 0.35))
ctx.addPath(tilePath)
ctx.setFillColor(color(0x1B1530))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let gradient = CGGradient(colorsSpace: space, colors: [color(0xFF9F43), color(0xFF4D79), color(0x7C3AED)] as CFArray, locations: [0, 0.5, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])

// Soft top glow
let glow = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 360, y: 880), startRadius: 0, endCenter: CGPoint(x: 360, y: 880), endRadius: 560, options: [])
ctx.restoreGState()

// Viewfinder brackets
let box = CGRect(x: 262, y: 262, width: 500, height: 500)
let arm: CGFloat = 150
let lw: CGFloat = 58
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0x2A0B3D, 0.35))
ctx.setStrokeColor(color(0xFFFFFF))
ctx.setLineWidth(lw)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
let corners: [(CGPoint, CGFloat, CGFloat)] = [
    (CGPoint(x: box.minX, y: box.maxY), 1, -1),
    (CGPoint(x: box.maxX, y: box.maxY), -1, -1),
    (CGPoint(x: box.minX, y: box.minY), 1, 1),
    (CGPoint(x: box.maxX, y: box.minY), -1, 1),
]
for (p, dx, dy) in corners {
    ctx.move(to: CGPoint(x: p.x, y: p.y + dy * arm))
    ctx.addLine(to: p)
    ctx.addLine(to: CGPoint(x: p.x + dx * arm, y: p.y))
}
ctx.strokePath()

// Shutter dot
let c = CGPoint(x: box.midX, y: box.midY)
ctx.setFillColor(color(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: c.x - 92, y: c.y - 92, width: 184, height: 184))
ctx.restoreGState()
ctx.setFillColor(color(0xFF4D79))
ctx.fillEllipse(in: CGRect(x: c.x - 46, y: c.y - 46, width: 92, height: 92))

guard let image = ctx.makeImage() else { fatalError("image") }
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
