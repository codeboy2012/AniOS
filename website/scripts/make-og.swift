// Draws public/og.png (1200×630) with the AniOS palette.
//   swift scripts/make-og.swift
import AppKit

let width = 1200
let height = 630
let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let ink = NSColor(srgbRed: 8 / 255, green: 9 / 255, blue: 12 / 255, alpha: 1)
let bone = NSColor(srgbRed: 242 / 255, green: 243 / 255, blue: 238 / 255, alpha: 1)
let yuzu = NSColor(srgbRed: 200 / 255, green: 255 / 255, blue: 77 / 255, alpha: 1)

ctx.setFillColor(ink.cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

// Soft yuzu glow on the right.
let glow = CGGradient(
  colorsSpace: CGColorSpaceCreateDeviceRGB(),
  colors: [yuzu.withAlphaComponent(0.34).cgColor, yuzu.withAlphaComponent(0).cgColor] as CFArray,
  locations: [0, 1]
)!
ctx.drawRadialGradient(
  glow,
  startCenter: CGPoint(x: 1010, y: 470), startRadius: 10,
  endCenter: CGPoint(x: 1010, y: 470), endRadius: 460, options: []
)

// Faint grid.
ctx.setStrokeColor(bone.withAlphaComponent(0.045).cgColor)
ctx.setLineWidth(1)
for x in stride(from: 0, through: width, by: 60) {
  ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: height))
}
for y in stride(from: 0, through: height, by: 60) {
  ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: width, y: y))
}
ctx.strokePath()

// Sparkle mark.
let sparkle = NSBezierPath()
sparkle.move(to: NSPoint(x: 96, y: 548))
sparkle.curve(to: NSPoint(x: 68, y: 478), controlPoint1: NSPoint(x: 92, y: 520), controlPoint2: NSPoint(x: 82, y: 500))
sparkle.curve(to: NSPoint(x: 34, y: 446), controlPoint1: NSPoint(x: 58, y: 466), controlPoint2: NSPoint(x: 46, y: 456))
sparkle.curve(to: NSPoint(x: 66, y: 412), controlPoint1: NSPoint(x: 52, y: 434), controlPoint2: NSPoint(x: 62, y: 424))
sparkle.curve(to: NSPoint(x: 96, y: 342), controlPoint1: NSPoint(x: 82, y: 392), controlPoint2: NSPoint(x: 92, y: 372))
sparkle.curve(to: NSPoint(x: 124, y: 412), controlPoint1: NSPoint(x: 100, y: 372), controlPoint2: NSPoint(x: 110, y: 392))
sparkle.curve(to: NSPoint(x: 158, y: 446), controlPoint1: NSPoint(x: 136, y: 426), controlPoint2: NSPoint(x: 146, y: 434))
sparkle.curve(to: NSPoint(x: 124, y: 478), controlPoint1: NSPoint(x: 144, y: 462), controlPoint2: NSPoint(x: 134, y: 470))
sparkle.curve(to: NSPoint(x: 96, y: 548), controlPoint1: NSPoint(x: 112, y: 500), controlPoint2: NSPoint(x: 102, y: 518))
sparkle.close()
yuzu.setFill()
sparkle.fill()

func text(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor, tracking: CGFloat = 0) {
  let font = NSFont.systemFont(ofSize: size, weight: weight)
  let attrs: [NSAttributedString.Key: Any] = [
    .font: font, .foregroundColor: color, .kern: tracking,
  ]
  NSAttributedString(string: value, attributes: attrs).draw(at: NSPoint(x: x, y: y))
}

text("AniOS", x: 92, y: 300, size: 132, weight: .bold, color: bone, tracking: -5)
text("Ani.pm, made native.", x: 96, y: 238, size: 38, weight: .semibold, color: bone, tracking: -1)
text(
  "A SwiftUI client for iPhone, iPad and Mac. No account. No analytics.",
  x: 96, y: 192, size: 22, weight: .regular,
  color: bone.withAlphaComponent(0.62)
)

ctx.setFillColor(yuzu.cgColor)
ctx.fill(CGRect(x: 96, y: 124, width: 64, height: 5))
text("2.0", x: 96, y: 72, size: 22, weight: .bold, color: yuzu, tracking: 1)
text("UNSIGNED IPA · SIDELOADING", x: 156, y: 74, size: 13, weight: .medium,
     color: bone.withAlphaComponent(0.5), tracking: 2)

NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: "public/og.png"))
print("wrote public/og.png")
