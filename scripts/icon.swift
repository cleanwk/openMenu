import AppKit

// Use the approved R2 artwork as the only source for all ten macOS representations.
let source = URL(fileURLWithPath: "Sources/OpenMenu/R2.png")
let data = try Data(contentsOf: source)
guard let original = NSBitmapImageRep(data: data)?.cgImage,
  original.width == 1024, original.height == 1024
else {
  throw CocoaError(.fileReadCorruptFile)
}
let folder = URL(fileURLWithPath: ".build/OpenMenu.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let px = side * scale
    let suffix = scale == 1 ? "" : "@2x"
    let target = folder.appendingPathComponent("icon_\(side)x\(side)\(suffix).png")
    if px == original.width {
      try data.write(to: target)
      continue
    }
    guard
      let context = CGContext(
        data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    context.interpolationQuality = .high
    context.draw(original, in: CGRect(x: 0, y: 0, width: px, height: px))
    guard let image = context.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: target)
  }
}
