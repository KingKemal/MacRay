#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation

/// Generates a crisp macOS 27 Liquid Glass squircle AppIcon asset catalog
/// (`16x16` through `1024x1024`, `@1x` and `@2x`) into `Resources/Assets.xcassets/AppIcon.appiconset/`.
let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let xcassetsURL = rootURL.appendingPathComponent("Resources/Assets.xcassets", isDirectory: true)
let appIconURL = xcassetsURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)

let fm = FileManager.default
try fm.createDirectory(at: appIconURL, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS standard icon inset (~8.5% margin for squircle)
    let margin = size * 0.08
    let iconRect = CGRect(x: margin, y: margin, width: size - margin * 2, height: size - margin * 2)
    let cornerRadius = iconRect.width * 0.225
    let squircle = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // 1. Soft drop shadow beneath squircle
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.045,
        color: CGColor(red: 0.02, green: 0.08, blue: 0.22, alpha: 0.35)
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.06, green: 0.16, blue: 0.42, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip to squircle and paint deep sapphire-to-cyan Liquid Glass gradient
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.04, green: 0.11, blue: 0.34, alpha: 1.0), // Deep sapphire bottom
        CGColor(red: 0.06, green: 0.36, blue: 0.68, alpha: 1.0), // Cobalt mid
        CGColor(red: 0.10, green: 0.72, blue: 0.88, alpha: 1.0), // Luminous cyan top
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: iconRect.minX, y: iconRect.minY),
            end: CGPoint(x: iconRect.maxX, y: iconRect.maxY),
            options: []
        )
    }

    // 3. Soft radial cyan glow behind center motif
    let glowColors = [
        CGColor(red: 0.45, green: 0.96, blue: 1.0, alpha: 0.50),
        CGColor(red: 0.20, green: 0.75, blue: 0.98, alpha: 0.12),
        CGColor(red: 0.10, green: 0.40, blue: 0.85, alpha: 0.0),
    ] as CFArray
    if let radial = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.55, 1.0]) {
        let center = CGPoint(x: iconRect.midX, y: iconRect.midY + iconRect.height * 0.06)
        ctx.drawRadialGradient(
            radial,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: iconRect.width * 0.56,
            options: []
        )
    }

    // 4. Frosted translucent Liquid Glass keycap card in center
    let keycapW = iconRect.width * 0.68
    let keycapH = iconRect.height * 0.56
    let keycapRect = CGRect(
        x: iconRect.midX - keycapW / 2,
        y: iconRect.midY - keycapH / 2 + iconRect.height * 0.04,
        width: keycapW,
        height: keycapH
    )
    let keycapPath = CGPath(roundedRect: keycapRect, cornerWidth: keycapW * 0.20, cornerHeight: keycapW * 0.20, transform: nil)
    ctx.addPath(keycapPath)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.18))
    ctx.fillPath()

    ctx.addPath(keycapPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.55))
    ctx.setLineWidth(max(1.0, size * 0.009))
    ctx.strokePath()

    // 5. Luminous vertical waveform bars along the bottom inside the squircle
    let barHeights: [CGFloat] = [0.10, 0.18, 0.27, 0.16, 0.30, 0.20, 0.11]
    let barCount = barHeights.count
    let barWidth = iconRect.width * 0.045
    let barGap = iconRect.width * 0.036
    let totalBarsWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * barGap
    let startX = iconRect.midX - totalBarsWidth / 2
    let baseY = iconRect.minY + iconRect.height * 0.14

    for (idx, relH) in barHeights.enumerated() {
        let h = iconRect.height * relH * 0.55
        let x = startX + CGFloat(idx) * (barWidth + barGap)
        let barRect = CGRect(x: x, y: baseY, width: barWidth, height: h)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.addPath(barPath)
        ctx.setFillColor(CGColor(red: 0.72, green: 0.98, blue: 1.0, alpha: 0.92))
        ctx.fillPath()
    }

    // 6. Crisp bilingual "A/文" keycap glyph motif rendered with CoreText
    let fontSize = keycapRect.height * 0.44
    let font = CTFontCreateWithName("SFProRounded-Bold" as CFString, fontSize, nil)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
    ]
    let motif = NSAttributedString(string: "A·文", attributes: attrs)
    let line = CTLineCreateWithAttributedString(motif)
    let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    let textX = keycapRect.midX - bounds.width / 2 - bounds.origin.x
    let textY = keycapRect.midY - bounds.height / 2 - bounds.origin.y + keycapRect.height * 0.02

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.008),
        blur: size * 0.025,
        color: CGColor(red: 0.02, green: 0.10, blue: 0.28, alpha: 0.45)
    )
    ctx.textPosition = CGPoint(x: textX, y: textY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()

    // 7. Top Liquid Glass specular sheen highlight + outer glass rim
    let sheenRect = CGRect(x: iconRect.minX, y: iconRect.midY + iconRect.height * 0.12, width: iconRect.width, height: iconRect.height * 0.42)
    let sheenColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.26),
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: sheenRect.midX, y: sheenRect.minY),
            end: CGPoint(x: sheenRect.midX, y: sheenRect.maxY),
            options: []
        )
    }

    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return png
}

let specs: [(size: Int, scale: Int, filename: String)] = [
    (16, 1, "icon_16x16.png"),
    (16, 2, "icon_16x16@2x.png"),
    (32, 1, "icon_32x32.png"),
    (32, 2, "icon_32x32@2x.png"),
    (128, 1, "icon_128x128.png"),
    (128, 2, "icon_128x128@2x.png"),
    (256, 1, "icon_256x256.png"),
    (256, 2, "icon_256x256@2x.png"),
    (512, 1, "icon_512x512.png"),
    (512, 2, "icon_512x512@2x.png"),
]

var imagesJSON: [[String: String]] = []
for spec in specs {
    let px = spec.size * spec.scale
    let data = renderIcon(pixelSize: px)
    try data.write(to: appIconURL.appendingPathComponent(spec.filename), options: .atomic)
    imagesJSON.append([
        "filename": spec.filename,
        "idiom": "mac",
        "scale": "\(spec.scale)x",
        "size": "\(spec.size)x\(spec.size)",
    ])
}

let rootContents: [String: Any] = ["info": ["author": "xcode", "version": 1]]
let iconContents: [String: Any] = ["images": imagesJSON, "info": ["author": "xcode", "version": 1]]

try JSONSerialization.data(withJSONObject: rootContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: xcassetsURL.appendingPathComponent("Contents.json"))
try JSONSerialization.data(withJSONObject: iconContents, options: [.prettyPrinted, .sortedKeys])
    .write(to: appIconURL.appendingPathComponent("Contents.json"))

print("Generated macOS 27 Liquid Glass AppIcon.appiconset (10 PNG assets) successfully.")
