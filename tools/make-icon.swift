// Draws Sizer's app icon into an .iconset folder: swift make-icon.swift <out.iconset>
import AppKit

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let body = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let bg = NSBezierPath(roundedRect: body, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(starting: NSColor(calibratedRed: 0.16, green: 0.45, blue: 0.95, alpha: 1),
               ending: NSColor(calibratedRed: 0.10, green: 0.25, blue: 0.62, alpha: 1))!.draw(in: bg, angle: -90)
    // a 2x2 grid of window tiles, one highlighted
    let pad = s * 0.19, gap = s * 0.04
    let tile = (s - 2 * pad - gap) / 2
    for (i, j) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
        let r = NSRect(x: pad + CGFloat(i) * (tile + gap), y: pad + CGFloat(j) * (tile + gap), width: tile, height: tile)
        let p = NSBezierPath(roundedRect: r, xRadius: s * 0.04, yRadius: s * 0.04)
        (i == 0 && j == 1 ? NSColor.white : NSColor.white.withAlphaComponent(0.35)).setFill()
        p.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! draw(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
