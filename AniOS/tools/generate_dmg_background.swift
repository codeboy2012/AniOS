#!/usr/bin/env swift
//
// Draws the Ani DMG background: the window a user sees after opening Ani.dmg.
// Run from anywhere:
//
//     swift AniOS/tools/generate_dmg_background.swift
//
// Output: AniOS/Branding/dmg/dmg-background.png (660×400) and @2x (1320×800).
// Icon slots the Finder layout uses: Ani at (165, 200), Applications at
// (495, 200), in a 660×400 point window.
//

import AppKit

let ink = NSColor(srgbRed: 0x0A / 255, green: 0x0C / 255, blue: 0x10 / 255, alpha: 1)
let inkDeep = NSColor(srgbRed: 0x05 / 255, green: 0x06 / 255, blue: 0x08 / 255, alpha: 1)
let bone = NSColor(srgbRed: 0xF2 / 255, green: 0xF3 / 255, blue: 0xEE / 255, alpha: 1)
let yuzu = NSColor(srgbRed: 0xC8 / 255, green: 0xFF / 255, blue: 0x4D / 255, alpha: 1)

func render(scale: CGFloat, to path: String) throws {
    let size = NSSize(width: 660, height: 400)
    let pixels = NSSize(width: size.width * scale, height: size.height * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(pixels.width),
                                     pixelsHigh: Int(pixels.height),
                                     bitsPerSample: 8,
                                     samplesPerPixel: 4,
                                     hasAlpha: true,
                                     isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0,
                                     bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "dmg", code: 1)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: scale, y: scale)

    // Background: ink with a soft yuzu bloom bottom-left and a deeper corner top-right.
    let gradient = NSGradient(colors: [ink, inkDeep])!
    gradient.draw(in: NSRect(origin: .zero, size: size), angle: -90)

    cg.saveGState()
    let bloom = NSRect(x: -60, y: -110, width: 420, height: 320)
    let bloomGradient = NSGradient(colors: [yuzu.withAlphaComponent(0.10),
                                            yuzu.withAlphaComponent(0.0)])!
    bloomGradient.draw(in: bloom, relativeCenterPosition: NSPoint(x: 0.1, y: 0.1))
    cg.restoreGState()

    // Wordmark, top-left.
    let wordmark = NSMutableAttributedString(string: "ANI", attributes: [
        .font: NSFont.systemFont(ofSize: 15, weight: .black),
        .foregroundColor: bone.withAlphaComponent(0.92),
        .kern: 5.0
    ])
    wordmark.append(NSAttributedString(string: "  ·", attributes: [
        .font: NSFont.systemFont(ofSize: 15, weight: .black),
        .foregroundColor: yuzu
    ]))
    wordmark.draw(at: NSPoint(x: 40, y: 350))

    // Title and subtitle on the left.
    let title = NSAttributedString(string: "Ani", attributes: [
        .font: NSFont.systemFont(ofSize: 40, weight: .heavy),
        .foregroundColor: bone
    ])
    title.draw(at: NSPoint(x: 40, y: 300))

    let subtitle = NSAttributedString(string: "Anime, everywhere you watch.", attributes: [
        .font: NSFont.systemFont(ofSize: 12, weight: .medium),
        .foregroundColor: bone.withAlphaComponent(0.45)
    ])
    subtitle.draw(at: NSPoint(x: 42, y: 278))

    // Drag direction: dashed arc from the app slot to the Applications slot.
    cg.setStrokeColor(bone.withAlphaComponent(0.28).cgColor)
    cg.setLineWidth(1)
    cg.setLineDash(phase: 0, lengths: [3, 5])
    cg.move(to: CGPoint(x: 235, y: 200))
    cg.addCurve(to: CGPoint(x: 425, y: 200),
                control1: CGPoint(x: 300, y: 232),
                control2: CGPoint(x: 360, y: 232))
    cg.strokePath()

    // Arrowhead.
    cg.setStrokeColor(yuzu.withAlphaComponent(0.85).cgColor)
    cg.setLineWidth(1.6)
    cg.setLineDash(phase: 0, lengths: [])
    cg.move(to: CGPoint(x: 414, y: 212))
    cg.addLine(to: CGPoint(x: 426, y: 200))
    cg.addLine(to: CGPoint(x: 414, y: 188))
    cg.strokePath()

    // Instruction under the icon row.
    let instruction = NSAttributedString(string: "Drag Ani into Applications",
                                         attributes: [
                                            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                            .foregroundColor: bone.withAlphaComponent(0.85)
                                         ])
    let instructionSize = instruction.size()
    instruction.draw(at: NSPoint(x: (size.width - instructionSize.width) / 2, y: 96))

    let hint = NSAttributedString(string: "Then open Ani from Applications or Launchpad.",
                                  attributes: [
                                    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
                                    .foregroundColor: bone.withAlphaComponent(0.38)
                                  ])
    let hintSize = hint.size()
    hint.draw(at: NSPoint(x: (size.width - hintSize.width) / 2, y: 76))

    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "dmg", code: 2)
    }
    try png.write(to: URL(fileURLWithPath: path))
    print("wrote \(path) (\(Int(pixels.width))×\(Int(pixels.height)))")
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let dir = root.appendingPathComponent("AniOS/Branding/dmg")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
try render(scale: 1, to: dir.appendingPathComponent("dmg-background.png").path)
try render(scale: 2, to: dir.appendingPathComponent("dmg-background@2x.png").path)
