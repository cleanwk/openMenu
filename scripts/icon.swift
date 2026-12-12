import AppKit

let folder = URL(fileURLWithPath: ".build/OpenMenu.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let px = side * scale
    let canvas = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: canvas)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 192, yRadius: 192)
    let top = NSColor(srgbRed: 0.22, green: 0.68, blue: 1, alpha: 1)
    let bottom = NSColor(srgbRed: 0.19, green: 0.20, blue: 0.84, alpha: 1)
    NSGradient(starting: bottom, ending: top)!.draw(in: tile, angle: 70)
    let cut = NSBezierPath()
    cut.move(to: NSPoint(x: 304, y: 252))
    cut.line(to: NSPoint(x: 304, y: 702))
    cut.curve(
      to: NSPoint(x: 374, y: 772), controlPoint1: NSPoint(x: 304, y: 748),
      controlPoint2: NSPoint(x: 328, y: 772))
    cut.line(to: NSPoint(x: 650, y: 772))
    cut.curve(
      to: NSPoint(x: 720, y: 702), controlPoint1: NSPoint(x: 696, y: 772),
      controlPoint2: NSPoint(x: 720, y: 748))
    cut.line(to: NSPoint(x: 720, y: 252))
    cut.line(to: NSPoint(x: 512, y: 374))
    cut.close()
    NSColor.white.setFill()
    cut.fill()
    let pen = NSColor(srgbRed: 0.20, green: 0.4, blue: 0.95, alpha: 1)
    pen.setFill()
    for (y, w) in [(610, 260), (500, 164)] {
      NSBezierPath(
        roundedRect: NSRect(x: 382, y: y, width: w, height: 48), xRadius: 24, yRadius: 24
      ).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 1 ? "" : "@2x"
    try canvas.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
  }
}
