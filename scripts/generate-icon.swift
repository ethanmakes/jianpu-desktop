#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path> [optional-preview-png-path]\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let previewPNG = CommandLine.arguments.count >= 3 ? URL(fileURLWithPath: CommandLine.arguments[2]) : nil

func srgbColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    return CGColor(colorSpace: cs, components: [r, g, b, alpha])!
}

func renderIconPNG(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Failed to allocate bitmap")
    }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    let nsContext = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS standard squircle padding (~9.2% inset on 1024px canvas)
    let inset = size * 0.092
    let outerRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let outerRadius = outerRect.width * 0.225

    // 1. Subtle drop shadow under keycap base
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.04,
        color: srgbColor(0x102D4C, alpha: 0.22)
    )
    let basePath = CGPath(roundedRect: outerRect, cornerWidth: outerRadius, cornerHeight: outerRadius, transform: nil)
    ctx.setFillColor(srgbColor(0xD8E7EE))
    ctx.addPath(basePath)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Keycap base bevel gradient (subtle porcelain side wall)
    ctx.saveGState()
    ctx.addPath(basePath)
    ctx.clip()
    let baseGrad = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colors: [srgbColor(0xECF4F7), srgbColor(0xCFE1E9)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        baseGrad,
        start: CGPoint(x: outerRect.midX, y: outerRect.maxY),
        end: CGPoint(x: outerRect.midX, y: outerRect.minY),
        options: []
    )
    ctx.restoreGState()

    // 3. Keycap outer rim stroke
    ctx.saveGState()
    ctx.setStrokeColor(srgbColor(0x102D4C, alpha: 0.14))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.addPath(basePath)
    ctx.strokePath()
    ctx.restoreGState()

    // 4. Raised keycap top surface (#FCFEFF porcelain)
    let topSideInset = outerRect.width * 0.075
    let topTopInset = outerRect.height * 0.055
    let topBottomInset = outerRect.height * 0.125
    let topRect = CGRect(
        x: outerRect.minX + topSideInset,
        y: outerRect.minY + topBottomInset,
        width: outerRect.width - topSideInset * 2,
        height: outerRect.height - topTopInset - topBottomInset
    )
    let topRadius = topRect.width * 0.18
    let topPath = CGPath(roundedRect: topRect, cornerWidth: topRadius, cornerHeight: topRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.008),
        blur: size * 0.018,
        color: srgbColor(0x102D4C, alpha: 0.10)
    )
    ctx.setFillColor(srgbColor(0xFCFEFF))
    ctx.addPath(topPath)
    ctx.fillPath()
    ctx.restoreGState()

    // Inner subtle highlight border on top keycap face
    ctx.saveGState()
    ctx.setStrokeColor(srgbColor(0x102D4C, alpha: 0.08))
    ctx.setLineWidth(max(0.75, size * 0.005))
    ctx.addPath(topPath)
    ctx.strokePath()
    ctx.restoreGState()

    // 5. Big bold "UL" centered in the keycap face (#102D4C deep blue)
    let fontSize = topRect.width * 0.54
    let baseFont = NSFont.systemFont(ofSize: fontSize, weight: .bold)
    let font: NSFont
    if let roundedDesc = baseFont.fontDescriptor.withDesign(.rounded),
       let roundedFont = NSFont(descriptor: roundedDesc, size: fontSize) {
        font = roundedFont
    } else {
        font = baseFont
    }

    let textColor = NSColor(
        srgbRed: CGFloat(0x10) / 255.0,
        green: CGFloat(0x2D) / 255.0,
        blue: CGFloat(0x4C) / 255.0,
        alpha: 1.0
    )
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: textColor,
        .kern: -fontSize * 0.02,
    ]
    let attrStr = NSAttributedString(string: "UL", attributes: attrs)
    let textBounds = attrStr.boundingRect(
        with: CGSize(width: topRect.width * 2, height: topRect.height * 2),
        options: [.usesLineFragmentOrigin, .usesFontLeading]
    )
    let drawX = topRect.midX - textBounds.width / 2 - textBounds.origin.x
    let drawY = topRect.midY - textBounds.height / 2 - textBounds.origin.y
    attrStr.draw(at: NSPoint(x: drawX, y: drawY))

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return pngData
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

// Standard macOS PNG-based ICNS chunks (keeps file compact while crisp at every DPI)
let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024),
]

var cache: [Int: Data] = [:]
var body = Data()

for (tag, px) in chunks {
    let png = cache[px] ?? {
        let rendered = renderIconPNG(pixelSize: px)
        cache[px] = rendered
        return rendered
    }()
    body.append(contentsOf: tag.utf8)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)

try FileManager.default.createDirectory(at: outputICNS.deletingLastPathComponent(), withIntermediateDirectories: true)
try icns.write(to: outputICNS)

if let previewPNG, let png512 = cache[512] {
    try png512.write(to: previewPNG)
}
