// Run with 'swift scripts/candidates.swift'. The 100-unit tile uses top-left coordinates.
import AppKit

typealias Path = CGMutablePath
typealias Point = CGPoint
extension Path {
  func m(_ x: Double, _ y: Double) { move(to: Point(x: x, y: y)) }
  func l(_ x: Double, _ y: Double) { addLine(to: Point(x: x, y: y)) }
  func c(_ a: Double, _ b: Double, _ d: Double, _ e: Double, _ x: Double, _ y: Double) {
    addCurve(to: Point(x: x, y: y), control1: Point(x: a, y: b), control2: Point(x: d, y: e))
  }
}
func rgb(_ hex: Int) -> CGColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1
  ).cgColor
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gradient(_ ctx: CGContext, _ start: Int, _ end: Int, _ a: Point, _ b: Point) {
  let g = CGGradient(
    colorsSpace: space, colors: [rgb(start), rgb(end)] as CFArray, locations: nil)!
  ctx.drawLinearGradient(
    g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
struct Palette {
  let letter: String
  let top: Int
  let bottom: Int
  let fold: Int
  init(_ letter: String, _ top: Int, _ bottom: Int, _ fold: Int) {
    self.letter = letter
    self.top = top
    self.bottom = bottom
    self.fold = fold
  }
}
let colors = [
  Palette("A", 0x4CA7FF, 0x1762F6, 0x143FBE),
  Palette("B", 0x9980FF, 0x6B47E8, 0x4521B4),
  Palette("C", 0xF285BD, 0xDD3980, 0xA91753),
  Palette("D", 0xFF8669, 0xF54B3E, 0xC32B2C),
  Palette("E", 0xEDA980, 0xC4764B, 0x9E522D),
  Palette("F", 0x29C9B1, 0x009988, 0x006960),
  Palette("G", 0x9CB999, 0x547E67, 0x315840),
  Palette("H", 0x505763, 0x1D222B, 0x070A12),
]
func icon(_ ctx: CGContext, _ id: Int, _ color: Palette = Palette("", 0xFFDA45, 0xFFBB16, 0xFF9D0C))
{
  ctx.saveGState()
  // The macOS icon occupies 824 of the 1024 pixels.
  ctx.translateBy(x: 100, y: 100)
  ctx.scaleBy(x: 8.24, y: 8.24)
  let tile = Path()
  tile.m(50, 0)
  tile.l(68, 0)
  tile.c(90, 0, 100, 10, 100, 32)
  tile.l(100, 68)
  tile.c(100, 90, 90, 100, 68, 100)
  tile.l(32, 100)
  tile.c(10, 100, 0, 90, 0, 68)
  tile.l(0, 32)
  tile.c(0, 10, 10, 0, 32, 0)
  tile.closeSubpath()
  ctx.addPath(tile)
  ctx.clip()
  gradient(ctx, 0xFFFFFF, 0xF6F6F4, Point(x: 50, y: 0), Point(x: 50, y: 100))
  var p = Path()
  func fill(_ shape: CGPath, _ top: Int? = nil, _ lower: Int? = nil) {
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip(using: .evenOdd)
    gradient(ctx, top ?? color.top, lower ?? color.bottom, Point(x: 55, y: 20), Point(x: 37, y: 79))
    ctx.restoreGState()
  }
  switch id {
  case 1:
    p.m(15, 58)
    p.c(15, 38, 31, 21, 50, 21)
    p.c(69, 21, 85, 38, 85, 58)
    p.c(85, 72, 78, 83, 70, 79)
    p.c(55, 73, 45, 73, 30, 79)
    p.c(22, 83, 15, 72, 15, 58)
  case 2:
    for x: Double in [17, 52] {
      p.m(x, 44)
      p.c(x, 23, x + 31, 22, x + 31, 44)
      p.c(x + 31, 59, x + 22, 71, x + 9, 75)
      p.c(x + 5, 76, x + 4, 73, x + 7, 70)
      p.c(x + 11, 66, x + 13, 62, x + 13, 59)
      p.c(x + 6, 58, x, 53, x, 44)
      p.closeSubpath()
    }
  case 3:
    p.m(23, 40)
    p.c(23, 26, 29, 20, 42, 20)
    p.l(58, 20)
    p.c(71, 20, 77, 26, 77, 40)
    p.l(77, 60)
    p.l(56, 81)
    p.l(42, 81)
    p.c(29, 81, 23, 75, 23, 61)
    fill(p)
    p = Path()
    p.m(56, 81)
    p.c(56, 66, 62, 60, 77, 60)
    p.l(59, 79)
    p.closeSubpath()
    fill(p, color.bottom, color.fold)
    p = Path()
  case 4:
    p.m(16, 47)
    p.c(16, 30, 32, 19, 50, 19)
    p.c(69, 19, 84, 30, 84, 47)
    p.c(84, 66, 66, 76, 47, 75)
    p.c(40, 81, 29, 84, 25, 82)
    p.c(23, 80, 31, 75, 29, 69)
    p.c(21, 64, 16, 56, 16, 47)
  case 5:
    for (i, angle) in [-24.0, 0.0, 24.0].enumerated() {
      ctx.saveGState()
      ctx.translateBy(x: 50, y: 73)
      ctx.rotate(by: angle * .pi / 180)
      ctx.translateBy(x: -50, y: -73)
      let r = CGPath(
        roundedRect: CGRect(x: 34, y: 18, width: 32, height: 61), cornerWidth: 10, cornerHeight: 10,
        transform: nil)
      fill(r, [0xFFED94, 0xFFDA46, 0xFFC427][i], [0xFFD953, 0xFFC627, 0xFFA917][i])
      ctx.restoreGState()
    }
  case 6:
    ctx.translateBy(x: 50, y: 50)
    ctx.rotate(by: -.pi / 4)
    ctx.translateBy(x: -50, y: -50)
    for x: Double in [12, 41] {
      p.addRoundedRect(
        in: CGRect(x: x, y: 32, width: 47, height: 36), cornerWidth: 18, cornerHeight: 18)
      p.addRoundedRect(
        in: CGRect(x: x + 10, y: 42, width: 27, height: 16), cornerWidth: 8, cornerHeight: 8)
      fill(p)
      p = Path()
    }
  case 7:
    for i in 0...1 {
      ctx.saveGState()
      if i == 1 {
        ctx.translateBy(x: 100, y: 0)
        ctx.scaleBy(x: -1, y: 1)
      }
      p.m(48, 75)
      p.c(40, 69, 32, 67, 22, 66)
      p.c(18, 66, 16, 63, 16, 59)
      p.l(16, 31)
      p.c(16, 26, 18, 24, 23, 25)
      p.c(38, 27, 48, 34, 48, 46)
      fill(p)
      p = Path()
      ctx.restoreGState()
    }
  case 8:
    p.m(24, 46)
    p.c(24, 9, 76, 9, 76, 46)
    p.l(76, 75)
    p.c(76, 82, 71, 84, 66, 80)
    p.l(54, 71)
    p.c(51, 69, 49, 69, 46, 71)
    p.l(34, 80)
    p.c(29, 84, 24, 82, 24, 75)
  case 9:
    p.m(16, 59)
    p.c(16, 13, 84, 13, 84, 59)
    p.closeSubpath()
    p.addRoundedRect(
      in: CGRect(x: 22, y: 65, width: 56, height: 10), cornerWidth: 5, cornerHeight: 5)
  default:
    p.addEllipse(in: CGRect(x: 18, y: 18, width: 64, height: 64))
    p.m(50, 29)
    p.c(53, 44, 56, 47, 71, 50)
    p.c(56, 53, 53, 56, 50, 71)
    p.c(47, 56, 44, 53, 29, 50)
    p.c(44, 47, 47, 44, 50, 29)
  }
  if !p.isEmpty {
    p.closeSubpath()
    fill(p)
  }
  ctx.restoreGState()
}
func render(_ name: String, _ width: Int, _ height: Int, draw: (CGContext) -> Void) throws {
  let ctx = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.translateBy(x: 0, y: CGFloat(height))
  ctx.scaleBy(x: 1, y: -1)
  draw(ctx)
  let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(
    using: .png, properties: [:])!
  try png.write(to: URL(fileURLWithPath: "docs/icons/\(name).png"))
}
for i in 1...10 { try render(String(format: "%02d", i), 1024, 1024) { icon($0, i) } }
try render("candidates", 1650, 800) { ctx in
  gradient(ctx, 0x2C73AF, 0x6DB6D3, Point(x: 0, y: 0), Point(x: 1470, y: 800))
  for i in 0..<10 {
    let x = Double(i % 5) * 316 + 193
    let y = Double(i / 5) * 384 + 160
    for (w, dx, dy) in [(280.0, 0.0, 0.0), (64.0, 52.0, 174.0), (36.0, 117.0, 174.0)] {
      ctx.saveGState()
      ctx.translateBy(x: x - w / 2 + dx - (w < 100 ? 32 : 0), y: y - w / 2 + dy)
      ctx.scaleBy(x: w / 1024, y: w / 1024)
      icon(ctx, i + 1)
      ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.translateBy(x: x - 49, y: y + 186)
    ctx.scaleBy(x: 1, y: -1)
    let label = NSAttributedString(
      string: String(format: "%02d", i + 1),
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 34, weight: .medium),
        .foregroundColor: NSColor.white,
      ])
    let line = CTLineCreateWithAttributedString(label)
    ctx.textPosition = Point(x: -23, y: 0)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
  }
}

let ids = [3, 8, 6]
try render("colors", 1904, 900) { ctx in
  gradient(ctx, 0x536277, 0x344255, Point(x: 50, y: 0), Point(x: 1800, y: 900))
  for (row, id) in ids.enumerated() {
    for (column, color) in colors.enumerated() {
      let x = 140 + Double(column) * 232
      let y = 136 + Double(row) * 288
      ctx.saveGState()
      ctx.translateBy(x: x - 108, y: y - 108)
      ctx.scaleBy(x: 216 / 1024, y: 216 / 1024)
      icon(ctx, id, color)
      ctx.restoreGState()
      ctx.saveGState()
      ctx.translateBy(x: x, y: y + 137)
      ctx.scaleBy(x: 1, y: -1)
      let label = NSAttributedString(
        string: "0\(id)\(color.letter)",
        attributes: [
          .font: NSFont.monospacedDigitSystemFont(ofSize: 33, weight: .medium),
          .foregroundColor: NSColor.white,
        ])
      let line = CTLineCreateWithAttributedString(label)
      ctx.textPosition = Point(x: -CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y: 0)
      CTLineDraw(line, ctx)
      ctx.restoreGState()
    }
  }
}
for id in ids {
  for color in colors {
    try render("0\(id)\(color.letter)", 1024, 1024) { icon($0, id, color) }
  }
}
