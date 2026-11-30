import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws the Ani identity mark and exports every raster the app targets need.
// Run with: swift AniOS/tools/generate_brand_assets.swift

enum Brand {
    static let inkTop = CGColor(red: 0.055, green: 0.063, blue: 0.078, alpha: 1)
    static let inkBottom = CGColor(red: 0.020, green: 0.024, blue: 0.031, alpha: 1)
    static let bone = CGColor(red: 0.949, green: 0.953, blue: 0.925, alpha: 1)
    static let yuzu = CGColor(red: 0.784, green: 1.000, blue: 0.302, alpha: 1)
    static let paper = CGColor(red: 0.965, green: 0.957, blue: 0.933, alpha: 1)

    /// The mark: a leaning chevron with a mitered apex and a yuzu crossbar.
    /// Stroked rather than filled so the counter stays open and the apex sharp.
    static func strokeMark(_ context: CGContext, in rect: CGRect, inset: CGFloat, color: CGColor) {
        let box = rect.insetBy(dx: inset * rect.width, dy: inset * rect.width)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let lean = (0.86 - y) * 0.06
            return CGPoint(x: box.minX + (x + lean) * box.width,
                           y: box.maxY - y * box.height)
        }
        let path = CGMutablePath()
        path.move(to: p(0.185, 0.86))
        path.addLine(to: p(0.50, 0.175))
        path.addLine(to: p(0.815, 0.86))
        context.addPath(path)
        context.setLineWidth(box.width * 0.175)
        context.setLineCap(.butt)
        context.setLineJoin(.miter)
        context.setMiterLimit(6)
        context.setStrokeColor(color)
        context.strokePath()
    }

    /// The shipping app mark: the same four-point sparkle `AniSparkle` draws in
    /// the interface, filled so it stays crisp even at 16 px.
    static func fillMark(_ context: CGContext, in rect: CGRect, inset: CGFloat, color: CGColor) {
        let box = rect.insetBy(dx: inset * rect.width, dy: inset * rect.width)
        let points = [
            CGPoint(x: box.minX + box.width * 0.52, y: box.maxY),
            CGPoint(x: box.maxX, y: box.maxY - box.height * 0.40),
            CGPoint(x: box.minX + box.width * 0.50, y: box.minY),
            CGPoint(x: box.minX, y: box.maxY - box.height * 0.58)
        ]
        let centre = CGPoint(x: box.midX + box.width * 0.01, y: box.midY)
        let path = CGMutablePath()
        path.move(to: points[0])
        for index in 0..<points.count {
            let from = points[index]
            let to = points[(index + 1) % points.count]
            let control1 = CGPoint(x: from.x + (centre.x - from.x) * 0.30,
                                   y: from.y + (centre.y - from.y) * 0.30)
            let control2 = CGPoint(x: to.x + (centre.x - to.x) * 0.30,
                                   y: to.y + (centre.y - to.y) * 0.30)
            path.addCurve(to: to, control1: control1, control2: control2)
        }
        path.closeSubpath()
        context.addPath(path)
        context.setFillColor(color)
        context.fillPath()
    }

    static func strokeCrossbar(_ context: CGContext, in rect: CGRect, inset: CGFloat) {
        let box = rect.insetBy(dx: inset * rect.width, dy: inset * rect.width)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let lean = (0.86 - y) * 0.06
            return CGPoint(x: box.minX + (x + lean) * box.width,
                           y: box.maxY - y * box.height)
        }
        let path = CGMutablePath()
        path.move(to: p(0.286, 0.612))
        path.addLine(to: p(0.714, 0.612))
        context.addPath(path)
        context.setLineWidth(box.width * 0.068)
        context.setLineCap(.butt)
        context.setStrokeColor(Brand.yuzu)
        context.strokePath()
    }
}

func makeContext(size: Int) -> CGContext {
    let context = CGContext(data: nil,
                            width: size,
                            height: size,
                            bitsPerComponent: 8,
                            bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setAllowsAntialiasing(true)
    context.interpolationQuality = .high
    return context
}

/// Full-bleed square icon: iOS/watchOS/Android store art.
func drawSquareIcon(size: Int, paperBackground: Bool = false) -> CGImage {
    let context = makeContext(size: size)
    let s = CGFloat(size)
    let full = CGRect(x: 0, y: 0, width: s, height: s)

    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: (paperBackground ? [Brand.paper, Brand.paper] : [Brand.inkTop, Brand.inkBottom]) as CFArray,
                              locations: [0, 1])!
    context.drawLinearGradient(gradient,
                               start: CGPoint(x: 0, y: s),
                               end: CGPoint(x: s, y: 0),
                               options: [])

    // A restrained glow behind the mark, so the icon has depth without noise.
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [Brand.yuzu.copy(alpha: 0.10)!, Brand.yuzu.copy(alpha: 0)!] as CFArray,
                          locations: [0, 1])!
    context.drawRadialGradient(glow,
                               startCenter: CGPoint(x: s * 0.30, y: s * 0.82), startRadius: 0,
                               endCenter: CGPoint(x: s * 0.30, y: s * 0.82), endRadius: s * 0.72,
                               options: [])

    // A cool prismatic counter-glow keeps the mark from reading as flat white.
    let iris = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [CGColor(red: 0.40, green: 0.55, blue: 1.0, alpha: 0.20),
                                   CGColor(red: 0.40, green: 0.55, blue: 1.0, alpha: 0)] as CFArray,
                          locations: [0, 1])!
    context.drawRadialGradient(iris,
                               startCenter: CGPoint(x: s * 0.72, y: s * 0.22), startRadius: 0,
                               endCenter: CGPoint(x: s * 0.72, y: s * 0.22), endRadius: s * 0.60,
                               options: [])

    let markRect = full.insetBy(dx: s * 0.18, dy: s * 0.18)
    Brand.fillMark(context, in: markRect, inset: 0,
                   color: paperBackground ? Brand.inkTop : Brand.bone)

    return context.makeImage()!
}

/// macOS art: a squircle with the standard macOS margin.
func drawMacIcon(size: Int) -> CGImage {
    let context = makeContext(size: size)
    let s = CGFloat(size)
    let inset = s * 0.085
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let squircle = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.2237, cornerHeight: rect.width * 0.2237, transform: nil)

    context.addPath(squircle)
    context.clip()

    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [Brand.inkTop, Brand.inkBottom] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])

    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [Brand.yuzu.copy(alpha: 0.10)!, Brand.yuzu.copy(alpha: 0)!] as CFArray,
                          locations: [0, 1])!
    context.drawRadialGradient(glow,
                               startCenter: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.82), startRadius: 0,
                               endCenter: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.82), endRadius: rect.width * 0.72,
                               options: [])

    let macMark = rect.insetBy(dx: rect.width * 0.16, dy: rect.width * 0.16)
    Brand.fillMark(context, in: macMark, inset: 0, color: Brand.bone)

    return context.makeImage()!
}

/// tvOS: 16:9 store art with the mark held to the safe area.
func drawTVIcon(width: Int, height: Int) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height,
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    let s = CGFloat(height)
    let full = CGRect(x: 0, y: 0, width: CGFloat(width), height: s)
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [Brand.inkTop, Brand.inkBottom] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
    let side = s * 0.60
    let markRect = CGRect(x: (full.width - side) / 2, y: (s - side) / 2, width: side, height: side)
    Brand.fillMark(context, in: markRect, inset: 0.06, color: Brand.bone)
    return context.makeImage()!
}

/// Android adaptive foreground: mark on transparent, inside the 66% safe zone.
func drawAndroidForeground(size: Int) -> CGImage {
    let context = makeContext(size: size)
    let s = CGFloat(size)
    let side = s * 0.56
    let rect = CGRect(x: (s - side) / 2, y: (s - side) / 2, width: side, height: side)
    Brand.fillMark(context, in: rect, inset: 0.04, color: Brand.bone)
    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let brand = root.appendingPathComponent("AniOS/Branding", isDirectory: true)

// Master artwork
write(drawSquareIcon(size: 1024), to: brand.appendingPathComponent("master/ani-icon-1024.png"))
write(drawSquareIcon(size: 1024, paperBackground: true), to: brand.appendingPathComponent("master/ani-icon-1024-light.png"))
write(drawMacIcon(size: 1024), to: brand.appendingPathComponent("master/ani-mac-1024.png"))

// iOS / iPadOS app icon (single-size asset catalog entry)
write(drawSquareIcon(size: 1024), to: root.appendingPathComponent("AniOS/AniOS/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"))

// macOS app icon set, written to both the brand archive and the asset catalog.
let iconSet = root.appendingPathComponent("AniOS/AniOS/Resources/Assets.xcassets/AppIcon.appiconset")
for size in [16, 32, 64, 128, 256, 512, 1024] {
    let image = drawMacIcon(size: size)
    write(image, to: brand.appendingPathComponent("macos/ani-mac-\(size).png"))
    write(image, to: iconSet.appendingPathComponent("mac-\(size).png"))
}
// 1x slots for the 32pt, 256pt and 512pt macOS icons: the file must be the
// slot's own point size, not the 2x rendering already written above.
write(drawMacIcon(size: 32), to: iconSet.appendingPathComponent("mac-32b.png"))
write(drawMacIcon(size: 256), to: iconSet.appendingPathComponent("mac-256b.png"))
write(drawMacIcon(size: 512), to: iconSet.appendingPathComponent("mac-512b.png"))

// tvOS store art and layered fallbacks
write(drawTVIcon(width: 1280, height: 768), to: brand.appendingPathComponent("tvos/ani-tv-1280x768.png"))
write(drawTVIcon(width: 800, height: 480), to: brand.appendingPathComponent("tvos/ani-tv-800x480.png"))
write(drawTVIcon(width: 400, height: 240), to: brand.appendingPathComponent("tvos/ani-tv-400x240@2x.png"))

// watchOS
write(drawSquareIcon(size: 1024), to: brand.appendingPathComponent("watchos/ani-watch-marketing-1024.png"))
for size in [44, 50, 54, 58, 87, 98, 108, 172, 196, 216] {
    write(drawSquareIcon(size: size), to: brand.appendingPathComponent("watchos/ani-watch-\(size).png"))
}

// Android legacy launcher icon + adaptive foreground
for size in [48, 72, 96, 144, 192] {
    write(drawSquareIcon(size: size), to: brand.appendingPathComponent("android/mipmap/ic_launcher-\(size).png"))
}
write(drawAndroidForeground(size: 432), to: brand.appendingPathComponent("android/mipmap/ic_launcher_foreground-432.png"))
write(drawAndroidForeground(size: 1024), to: brand.appendingPathComponent("android/ic_launcher_foreground-1024.png"))

// Preview sheet: 1024, 180, 96, 48, 24 on both backgrounds.
let sheetW = 1400
let sheetH = 760
let sheet = CGContext(data: nil, width: sheetW, height: sheetH, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let dark = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                      colors: [CGColor(red: 0.07, green: 0.075, blue: 0.09, alpha: 1),
                               CGColor(red: 0.03, green: 0.033, blue: 0.04, alpha: 1)] as CFArray, locations: [0, 1])!
sheet.drawLinearGradient(dark, start: CGPoint(x: 0, y: sheetH), end: CGPoint(x: sheetW, y: 0), options: [])
sheet.setFillColor(CGColor(red: 0.965, green: 0.957, blue: 0.933, alpha: 1))
sheet.fill(CGRect(x: 0, y: 0, width: sheetW, height: 240))
let hero = drawSquareIcon(size: 1024)
sheet.draw(hero, in: CGRect(x: 90, y: 250, width: 470, height: 470))
var x: CGFloat = 640
for size in [180, 96, 48, 24] {
    let image = drawSquareIcon(size: 1024)
    let box = CGFloat(size)
    sheet.draw(image, in: CGRect(x: x, y: 250 + (470 - box) / 2, width: box, height: box))
    x += box + 34
}
// light strip copies
sheet.setFillColor(CGColor(red: 0.145, green: 0.15, blue: 0.17, alpha: 1))
let lightImage = drawSquareIcon(size: 1024, paperBackground: true)
var lx: CGFloat = 90
for size in [120, 80, 48, 24] {
    let box = CGFloat(size)
    sheet.draw(lightImage, in: CGRect(x: lx, y: 40 + (140 - box) / 2, width: box, height: box))
    lx += box + 28
}
write(sheet.makeImage()!, to: brand.appendingPathComponent("preview/ani-icon-preview.png"))

print("Brand assets written to \(brand.path)")
