#!/usr/bin/env python3
"""
Unified Translator Icon & Menu Bar Template Generator for MacRay (macOS & iOS).
Renders crisp vector two-overlapping-bubbles + exchange arrows (⇄) assets in:
  - Soft Light theme (#F2F4F9 / #FBFAFE, indigo #3B5BDB & violet #7950F2 — zero pure white)
  - Dark theme (#161822 / #1E1C26, soft indigo #748FFC & soft violet #B197FC)
  - macOS Menu Bar template icon (StatusBarTranslateTemplate 18x18 @1x & 36x36 @2x, isTemplate)
Uses macOS native CoreGraphics via `swift` so zero third-party Python packages are required.
"""

import os
import shutil
import subprocess
from pathlib import Path

SWIFT_RENDERER = r'''
import AppKit
import CoreGraphics
import Foundation

let repoRoot = URL(fileURLWithPath: CommandLine.arguments[1])
let xcassets = repoRoot.appendingPathComponent("Resources/Assets.xcassets")

struct RGBA {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
    let a: CGFloat

    init(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1.0) {
        self.r = CGFloat(r) / 255.0
        self.g = CGFloat(g) / 255.0
        self.b = CGFloat(b) / 255.0
        self.a = a
    }

    var nsColor: NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
    }

    var cgColor: CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }
}

// Soft Light theme (no pure white)
let lightBgTop = RGBA(251, 250, 254)    // #FBFAFE
let lightBgBottom = RGBA(242, 244, 249) // #F2F4F9
let lightBorder = RGBA(220, 225, 237)
let lightBackBubble = RGBA(121, 80, 242) // #7950F2
let lightFrontBubble = RGBA(59, 91, 219) // #3B5BDB
let lightArrowGlyph = RGBA(244, 246, 251) // #F4F6FB (soft off-white, never #FFFFFF)

// Dark theme
let darkBgTop = RGBA(30, 28, 38)        // #1E1C26
let darkBgBottom = RGBA(22, 24, 34)     // #161822
let darkBorder = RGBA(255, 255, 255, 0.10)
let darkBackBubble = RGBA(177, 151, 252) // #B197FC
let darkFrontBubble = RGBA(116, 143, 252) // #748FFC
let darkArrowGlyph = RGBA(22, 24, 34)   // #161822

/// Builds separate rounded body + tail paths so winding rules NEVER create a notch at the join.
func drawSpeechBubble(rect: CGRect, radius: CGFloat, tailOnLeft: Bool, fill: NSColor, haloColor: NSColor? = nil, haloWidth: CGFloat = 0) {
    let body = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let tailW = max(rect.width * 0.18, 2.2)
    let tailH = max(rect.height * 0.155, 2.0)
    let overlapY = rect.maxY - max(2.0, rect.height * 0.10)
    let tail = NSBezierPath()
    if tailOnLeft {
        let baseLeft = rect.minX + rect.width * 0.21
        let baseRight = baseLeft + tailW
        let tipX = baseLeft - tailW * 0.18
        let tipY = rect.maxY + tailH
        tail.move(to: NSPoint(x: baseLeft, y: overlapY))
        tail.line(to: NSPoint(x: tipX, y: tipY))
        tail.line(to: NSPoint(x: baseRight, y: overlapY))
        tail.close()
    } else {
        let baseRight = rect.maxX - rect.width * 0.21
        let baseLeft = baseRight - tailW
        let tipX = baseRight + tailW * 0.18
        let tipY = rect.maxY + tailH
        tail.move(to: NSPoint(x: baseLeft, y: overlapY))
        tail.line(to: NSPoint(x: tipX, y: tipY))
        tail.line(to: NSPoint(x: baseRight, y: overlapY))
        tail.close()
    }

    if let haloColor, haloWidth > 0 {
        haloColor.setStroke()
        haloColor.setFill()
        body.lineJoinStyle = .round
        body.lineWidth = haloWidth
        body.stroke()
        tail.lineJoinStyle = .round
        tail.lineWidth = haloWidth
        tail.stroke()
    }

    fill.setFill()
    body.fill()
    tail.fill()
}

/// Draws crisp bidirectional exchange/translation arrows (⇄) centered at (cx, cy).
func drawExchangeArrows(cx: CGFloat, cy: CGFloat, span: CGFloat, strokeWidth: CGFloat, color: NSColor, verticalGapFactor: CGFloat = 0.24) {
    color.setStroke()
    let half = span * 0.5
    let dy = span * verticalGapFactor
    let head = span * 0.22

    // Top arrow pointing right (→)
    let topY = cy - dy
    let top = NSBezierPath()
    top.lineWidth = strokeWidth
    top.lineCapStyle = .round
    top.lineJoinStyle = .round
    top.move(to: NSPoint(x: cx - half, y: topY))
    top.line(to: NSPoint(x: cx + half, y: topY))
    top.move(to: NSPoint(x: cx + half - head, y: topY - head * 0.82))
    top.line(to: NSPoint(x: cx + half, y: topY))
    top.line(to: NSPoint(x: cx + half - head, y: topY + head * 0.82))
    top.stroke()

    // Bottom arrow pointing left (←)
    let botY = cy + dy
    let bot = NSBezierPath()
    bot.lineWidth = strokeWidth
    bot.lineCapStyle = .round
    bot.lineJoinStyle = .round
    bot.move(to: NSPoint(x: cx + half, y: botY))
    bot.line(to: NSPoint(x: cx - half, y: botY))
    bot.move(to: NSPoint(x: cx - half + head, y: botY - head * 0.82))
    bot.line(to: NSPoint(x: cx - half, y: botY))
    bot.line(to: NSPoint(x: cx - half + head, y: botY + head * 0.82))
    bot.stroke()
}

func renderAppIcon(pixelSize: Int, isDark: Bool, maskSquircle: Bool) -> NSBitmapImageRep {
    let s = CGFloat(pixelSize)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Flip coordinate system so y=0 is top (matching UI/Pillow conventions cleanly)
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1)

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let outerRect: CGRect
    let outerRadius: CGFloat
    if maskSquircle {
        // Standard macOS icon inset for clean Dock alignment across macOS & iOS previews
        let inset = s * 0.08
        outerRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
        outerRadius = outerRect.width * 0.228
    } else {
        outerRect = CGRect(x: 0, y: 0, width: s, height: s)
        outerRadius = 0
    }

    let bgPath = maskSquircle
        ? NSBezierPath(roundedRect: outerRect, xRadius: outerRadius, yRadius: outerRadius)
        : NSBezierPath(rect: outerRect)

    if maskSquircle && pixelSize >= 64 {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.014),
            blur: s * 0.032,
            color: CGColor(red: 0.04, green: 0.06, blue: 0.14, alpha: isDark ? 0.45 : 0.16)
        )
        (isDark ? darkBgBottom.nsColor : lightBgBottom.nsColor).setFill()
        bgPath.fill()
        ctx.restoreGState()
    }

    ctx.saveGState()
    bgPath.addClip()

    // Soft Light (#FBFAFE -> #F2F4F9) or Dark (#1E1C26 -> #161822) gradient fill
    let gradColors = isDark
        ? [darkBgTop.cgColor, darkBgBottom.cgColor]
        : [lightBgTop.cgColor, lightBgBottom.cgColor]
    let grad = CGGradient(colorsSpace: cs, colors: gradColors as CFArray, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: outerRect.minX, y: outerRect.minY),
        end: CGPoint(x: outerRect.maxX, y: outerRect.maxY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let u = outerRect.width
    let ox = outerRect.minX
    let oy = outerRect.minY

    // Back bubble (top-left, violet)
    let backRect = CGRect(
        x: ox + u * 0.145,
        y: oy + u * 0.155,
        width: u * 0.49,
        height: u * 0.41
    )
    let bubbleRadius = u * 0.125
    drawSpeechBubble(
        rect: backRect,
        radius: bubbleRadius,
        tailOnLeft: true,
        fill: isDark ? darkBackBubble.nsColor : lightBackBubble.nsColor
    )

    // Subtle abstract text lines inside back bubble for clear dialogue/translation cue
    let hintLineColor = isDark
        ? RGBA(22, 24, 34, 0.36).nsColor
        : RGBA(244, 246, 251, 0.72).nsColor
    hintLineColor.setStroke()
    let hintStroke = max(1.2, u * 0.032)
    for (idx, widthFrac) in [0.24, 0.16].enumerated() {
        let ly = backRect.minY + backRect.height * (0.34 + CGFloat(idx) * 0.23)
        let line = NSBezierPath()
        line.lineWidth = hintStroke
        line.lineCapStyle = .round
        line.move(to: NSPoint(x: backRect.minX + backRect.width * 0.18, y: ly))
        line.line(to: NSPoint(x: backRect.minX + backRect.width * (0.18 + widthFrac), y: ly))
        line.stroke()
    }

    // Front bubble (bottom-right, indigo-blue) with crisp background-colored separation halo
    let frontRect = CGRect(
        x: ox + u * 0.365,
        y: oy + u * 0.375,
        width: u * 0.49,
        height: u * 0.41
    )
    drawSpeechBubble(
        rect: frontRect,
        radius: bubbleRadius,
        tailOnLeft: false,
        fill: isDark ? darkFrontBubble.nsColor : lightFrontBubble.nsColor,
        haloColor: isDark ? darkBgBottom.nsColor : lightBgBottom.nsColor,
        haloWidth: max(1.5, u * 0.055)
    )

    // Crisp exchange symbol (⇄) centered inside the front translation bubble
    let arrowColor = isDark ? darkArrowGlyph.nsColor : lightArrowGlyph.nsColor
    drawExchangeArrows(
        cx: frontRect.midX,
        cy: frontRect.midY,
        span: frontRect.width * 0.46,
        strokeWidth: max(1.4, u * 0.044),
        color: arrowColor
    )

    // Subtle border rim
    if maskSquircle {
        let borderPath = NSBezierPath(
            roundedRect: outerRect.insetBy(dx: max(0.5, s * 0.004), dy: max(0.5, s * 0.004)),
            xRadius: outerRadius,
            yRadius: outerRadius
        )
        (isDark ? darkBorder.nsColor : lightBorder.nsColor).setStroke()
        borderPath.lineWidth = max(1.0, s * 0.008)
        borderPath.stroke()
    }

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!)
}

/// Renders a razor-sharp monochrome template icon (18x18pt @1x = 18px, @2x = 36px) for macOS NSStatusBar.
/// Uses pure opaque black strokes & cutouts (`alpha = 1.0`, zero semi-transparent gray wash) so macOS
/// renders 100% crisp dark ink on light menu bars and 100% crisp white ink on dark menu bars.
func renderMenuBarTemplate(pixelSize: Int) -> NSBitmapImageRep {
    let s = CGFloat(pixelSize)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1)

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let stroke = max(1.25, s * 0.072) // ~2.6px at 36x36 (@2x) => ~1.3pt crisp vector line

    // 1. Back speech bubble (clean outlined bubble, top-left)
    let backRect = CGRect(x: s * 0.08, y: s * 0.10, width: s * 0.54, height: s * 0.44)
    let backBody = NSBezierPath(roundedRect: backRect, xRadius: s * 0.13, yRadius: s * 0.13)
    NSColor.black.setStroke()
    backBody.lineWidth = stroke
    backBody.stroke()

    let backTail = NSBezierPath()
    backTail.move(to: NSPoint(x: backRect.minX + backRect.width * 0.20, y: backRect.maxY - stroke * 0.3))
    backTail.line(to: NSPoint(x: backRect.minX + backRect.width * 0.14, y: backRect.maxY + s * 0.09))
    backTail.line(to: NSPoint(x: backRect.minX + backRect.width * 0.38, y: backRect.maxY - stroke * 0.3))
    backTail.close()
    NSColor.black.setFill()
    backTail.fill()

    // 2. Clear mask under front speech bubble (+ separation gap) so back bubble stops cleanly behind it
    let frontRect = CGRect(x: s * 0.32, y: s * 0.34, width: s * 0.60, height: s * 0.48)
    let frontBody = NSBezierPath(roundedRect: frontRect, xRadius: s * 0.135, yRadius: s * 0.135)

    ctx.saveGState()
    ctx.setBlendMode(.clear)
    NSColor.black.setFill()
    NSColor.black.setStroke()
    frontBody.fill()
    frontBody.lineWidth = stroke * 1.6
    frontBody.stroke()
    ctx.restoreGState()

    // 3. Front speech bubble (clean outlined bubble + crisp ⇄ inside for open, airy legibility on 18x18 menu bar)
    NSColor.black.setStroke()
    frontBody.lineWidth = stroke
    frontBody.stroke()

    let frontTail = NSBezierPath()
    frontTail.move(to: NSPoint(x: frontRect.maxX - frontRect.width * 0.38, y: frontRect.maxY - stroke * 0.3))
    frontTail.line(to: NSPoint(x: frontRect.maxX - frontRect.width * 0.14, y: frontRect.maxY + s * 0.09))
    frontTail.line(to: NSPoint(x: frontRect.maxX - frontRect.width * 0.20, y: frontRect.maxY - stroke * 0.3))
    frontTail.close()
    NSColor.black.setFill()
    frontTail.fill()

    drawExchangeArrows(
        cx: frontRect.midX,
        cy: frontRect.midY,
        span: frontRect.width * 0.54,
        strokeWidth: max(1.15, s * 0.062),
        color: .black,
        verticalGapFactor: 0.28
    )

    NSGraphicsContext.restoreGraphicsState()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!)
}

func writePNG(_ rep: NSBitmapImageRep, pointSize: Int, to url: URL) throws {
    rep.size = NSSize(width: pointSize, height: pointSize)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG: \(url.path)")
    }
    try data.write(to: url, options: .atomic)
}

func writeJSON(_ obj: Any, to url: URL) throws {
    let data = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
    var str = String(data: data, encoding: .utf8)! + "\n"
    str = str.replacingOccurrences(of: "\\/", with: "/")
    try str.data(using: .utf8)!.write(to: url, options: .atomic)
}

// 1. AppIcon.appiconset (macOS 1x/2x Any+Dark + iOS 1024x1024 Any+Dark)
let appIconDir = xcassets.appendingPathComponent("AppIcon.appiconset")
try? FileManager.default.removeItem(at: appIconDir)
try FileManager.default.createDirectory(at: appIconDir, withIntermediateDirectories: true)

let macSlots: [(pt: Int, scale: Int, px: Int, base: String, dark: String)] = [
    (16, 1, 16, "icon_16x16.png", "icon_16x16_dark.png"),
    (16, 2, 32, "icon_16x16@2x.png", "icon_16x16@2x_dark.png"),
    (32, 1, 32, "icon_32x32.png", "icon_32x32_dark.png"),
    (32, 2, 64, "icon_32x32@2x.png", "icon_32x32@2x_dark.png"),
    (128, 1, 128, "icon_128x128.png", "icon_128x128_dark.png"),
    (128, 2, 256, "icon_128x128@2x.png", "icon_128x128@2x_dark.png"),
    (256, 1, 256, "icon_256x256.png", "icon_256x256_dark.png"),
    (256, 2, 512, "icon_256x256@2x.png", "icon_256x256@2x_dark.png"),
    (512, 1, 512, "icon_512x512.png", "icon_512x512_dark.png"),
    (512, 2, 1024, "icon_512x512@2x.png", "icon_512x512@2x_dark.png"),
]

var appIconImages: [[String: Any]] = []
for slot in macSlots {
    try writePNG(renderAppIcon(pixelSize: slot.px, isDark: false, maskSquircle: true), pointSize: slot.pt, to: appIconDir.appendingPathComponent(slot.base))
    appIconImages.append([
        "filename": slot.base,
        "idiom": "mac",
        "scale": "\(slot.scale)x",
        "size": "\(slot.pt)x\(slot.pt)"
    ])
}

// iOS 1024x1024 universal full-bleed icons (Light/Any & Dark — native actool dark-appearance slots)
try writePNG(renderAppIcon(pixelSize: 1024, isDark: false, maskSquircle: false), pointSize: 1024, to: appIconDir.appendingPathComponent("icon_1024_ios_light.png"))
try writePNG(renderAppIcon(pixelSize: 1024, isDark: true, maskSquircle: false), pointSize: 1024, to: appIconDir.appendingPathComponent("icon_1024_ios_dark.png"))
appIconImages.append([
    "filename": "icon_1024_ios_light.png",
    "idiom": "universal",
    "platform": "ios",
    "size": "1024x1024"
])
appIconImages.append([
    "appearances": [["appearance": "luminosity", "value": "dark"]],
    "filename": "icon_1024_ios_dark.png",
    "idiom": "universal",
    "platform": "ios",
    "size": "1024x1024"
])

try writeJSON([
    "images": appIconImages,
    "info": ["author": "xcode", "version": 1]
], to: appIconDir.appendingPathComponent("Contents.json"))

// 2. MacRayBrandIcon.imageset (High-res 512pt @2x = 1024px Light/Any & Dark for UI + macOS appearance adaptation)
let brandDir = xcassets.appendingPathComponent("MacRayBrandIcon.imageset")
try? FileManager.default.removeItem(at: brandDir)
try FileManager.default.createDirectory(at: brandDir, withIntermediateDirectories: true)
try writePNG(renderAppIcon(pixelSize: 1024, isDark: false, maskSquircle: true), pointSize: 512, to: brandDir.appendingPathComponent("MacRayBrandIconLight.png"))
try writePNG(renderAppIcon(pixelSize: 1024, isDark: true, maskSquircle: true), pointSize: 512, to: brandDir.appendingPathComponent("MacRayBrandIconDark.png"))
try writeJSON([
    "images": [
        ["filename": "MacRayBrandIconLight.png", "idiom": "universal", "scale": "2x"],
        [
            "appearances": [["appearance": "luminosity", "value": "dark"]],
            "filename": "MacRayBrandIconDark.png",
            "idiom": "universal",
            "scale": "2x"
        ]
    ],
    "info": ["author": "xcode", "version": 1]
], to: brandDir.appendingPathComponent("Contents.json"))

// 3. KMLDLogo.imageset (Unified Light/Any & Dark brand mark)
let kmldDir = xcassets.appendingPathComponent("KMLDLogo.imageset")
try? FileManager.default.removeItem(at: kmldDir)
try FileManager.default.createDirectory(at: kmldDir, withIntermediateDirectories: true)
try writePNG(renderAppIcon(pixelSize: 256, isDark: false, maskSquircle: true), pointSize: 128, to: kmldDir.appendingPathComponent("KMLDLogo.png"))
try writePNG(renderAppIcon(pixelSize: 256, isDark: true, maskSquircle: true), pointSize: 128, to: kmldDir.appendingPathComponent("KMLDLogoDark.png"))
try writeJSON([
    "images": [
        ["filename": "KMLDLogo.png", "idiom": "universal", "scale": "2x"],
        [
            "appearances": [["appearance": "luminosity", "value": "dark"]],
            "filename": "KMLDLogoDark.png",
            "idiom": "universal",
            "scale": "2x"
        ]
    ],
    "info": ["author": "xcode", "version": 1]
], to: kmldDir.appendingPathComponent("Contents.json"))

// 4. StatusBarTranslateTemplate.imageset (18x18 @1x and 36x36 @2x template icon)
let statusDir = xcassets.appendingPathComponent("StatusBarTranslateTemplate.imageset")
try? FileManager.default.removeItem(at: statusDir)
try FileManager.default.createDirectory(at: statusDir, withIntermediateDirectories: true)
try writePNG(renderMenuBarTemplate(pixelSize: 18), pointSize: 18, to: statusDir.appendingPathComponent("StatusBarTranslateTemplate.png"))
try writePNG(renderMenuBarTemplate(pixelSize: 36), pointSize: 18, to: statusDir.appendingPathComponent("StatusBarTranslateTemplate@2x.png"))
try writeJSON([
    "images": [
        ["filename": "StatusBarTranslateTemplate.png", "idiom": "mac", "scale": "1x"],
        ["filename": "StatusBarTranslateTemplate@2x.png", "idiom": "mac", "scale": "2x"]
    ],
    "info": ["author": "xcode", "version": 1],
    "properties": ["template-rendering-intent": "template"]
], to: statusDir.appendingPathComponent("Contents.json"))
'''


def generate_for_repo(repo_root: Path):
    env = os.environ.copy()
    if Path("/Applications/Xcode.app/Contents/Developer").exists():
        env.setdefault("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
    swift_bin = shutil.which("swift", path=env.get("PATH")) or "/usr/bin/swift"
    subprocess.run(
        [swift_bin, "-", str(repo_root)],
        input=SWIFT_RENDERER,
        text=True,
        env=env,
        check=True,
    )


if __name__ == "__main__":
    repo = Path(__file__).resolve().parent.parent
    generate_for_repo(repo)
    print("Generated unified translator icons (Light/Dark macOS + iOS 1024) & StatusBarTranslateTemplate@2x.")
