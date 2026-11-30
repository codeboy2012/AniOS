// Draws the beta app icon from the stable master, with a clear BETA band.
//   swift AniOS/tools/generate_beta_icon.swift
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent(
  "AniOS/AniOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
let outputDir = root.appendingPathComponent(
  "AniOS/AniOS/Resources/Assets.xcassets/AppIconBeta.appiconset")
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let size = 1024
let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
  colorSpaceName: .deviceRGB, bytesPerRow: size * 4, bitsPerPixel: 32
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let ink = NSColor(srgbRed: 8 / 255, green: 9 / 255, blue: 12 / 255, alpha: 1)
let amber = NSColor(srgbRed: 255 / 255, green: 177 / 255, blue: 91 / 255, alpha: 1)
ctx.setFillColor(ink.cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

if let image = NSImage(contentsOf: source) {
  image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
}

// Full-width band at the bottom; survives the iOS icon mask and reads at 60 px.
ctx.setFillColor(amber.cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: size, height: 218))

let font = NSFont.systemFont(ofSize: 104, weight: .heavy)
let attrs: [NSAttributedString.Key: Any] = [
  .font: font,
  .foregroundColor: ink,
  .kern: 12,
]
let label = NSAttributedString(string: "BETA", attributes: attrs)
let bounds = label.size()
label.draw(at: NSPoint(x: (CGFloat(size) - bounds.width) / 2, y: 218 - bounds.height - 30))

NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: outputDir.appendingPathComponent("Beta-AppIcon-1024.png"))

// macOS slices, generated from the same master.
let macSizes: [(String, Int)] = [
  ("Beta-mac-16.png", 16), ("Beta-mac-32.png", 32), ("Beta-mac-32b.png", 32),
  ("Beta-mac-64.png", 64), ("Beta-mac-128.png", 128), ("Beta-mac-256.png", 256),
  ("Beta-mac-256b.png", 256), ("Beta-mac-512.png", 512), ("Beta-mac-512b.png", 512),
  ("Beta-mac-1024.png", 1024),
]
for (name, pixels) in macSizes {
  let task = Process()
  task.launchPath = "/usr/bin/sips"
  task.arguments = [
    "-z", "\(pixels)", "\(pixels)",
    outputDir.appendingPathComponent("Beta-AppIcon-1024.png").path,
    "--out", outputDir.appendingPathComponent(name).path,
  ]
  try! task.run()
  task.waitUntilExit()
}
print("wrote beta icon set")
