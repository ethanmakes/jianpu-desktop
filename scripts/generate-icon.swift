#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func srgbColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: srgb, components: [r, g, b, alpha])!
}

/// Renders the keycap icon directly from vector paths and CoreText glyphs at the exact target pixel resolution
/// (never scaling from another bitmap).
func renderVectorIconCGImage(pixelSize: Int) -> CGImage {
    let size = CGFloat(pixelSize)

    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: srgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext for \(pixelSize)x\(pixelSize)")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    ctx.setAllowsFontSmoothing(true)
    ctx.setShouldSmoothFonts(false)

    // At small sizes (16px / 32px / 64px), tighten outer margin slightly so the keycap & "UL" stay crisp in System Settings lists
    let insetRatio: CGFloat = pixelSize <= 32 ? 0.062 : (pixelSize <= 64 ? 0.078 : 0.092)
    let inset = round(size * insetRatio)
    let outerRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let outerRadius = outerRect.width * 0.225

    // 1. Subtle drop shadow under keycap base
    ctx.saveGState()
    if pixelSize >= 32 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -size * 0.018),
            blur: size * 0.038,
            color: srgbColor(0x102D4C, alpha: 0.22)
        )
    }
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
        colorsSpace: srgb,
        colors: [srgbColor(0xECF4F7), srgbColor(0xCBE0E8)] as CFArray,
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
    ctx.setStrokeColor(srgbColor(0x102D4C, alpha: pixelSize <= 32 ? 0.22 : 0.15))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.addPath(basePath)
    ctx.strokePath()
    ctx.restoreGState()

    // 4. Raised keycap top surface (#FCFEFF porcelain)
    let topSideInset = outerRect.width * (pixelSize <= 32 ? 0.065 : 0.075)
    let topTopInset = outerRect.height * (pixelSize <= 32 ? 0.05 : 0.055)
    let topBottomInset = outerRect.height * (pixelSize <= 32 ? 0.105 : 0.125)
    let topRect = CGRect(
        x: outerRect.minX + topSideInset,
        y: outerRect.minY + topBottomInset,
        width: outerRect.width - topSideInset * 2,
        height: outerRect.height - topTopInset - topBottomInset
    )
    let topRadius = topRect.width * 0.18
    let topPath = CGPath(roundedRect: topRect, cornerWidth: topRadius, cornerHeight: topRadius, transform: nil)

    ctx.saveGState()
    if pixelSize >= 32 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -size * 0.008),
            blur: size * 0.016,
            color: srgbColor(0x102D4C, alpha: 0.10)
        )
    }
    ctx.setFillColor(srgbColor(0xFCFEFF))
    ctx.addPath(topPath)
    ctx.fillPath()
    ctx.restoreGState()

    // Inner subtle highlight border on top keycap face
    ctx.saveGState()
    ctx.setStrokeColor(srgbColor(0x102D4C, alpha: 0.09))
    ctx.setLineWidth(max(0.75, size * 0.005))
    ctx.addPath(topPath)
    ctx.strokePath()
    ctx.restoreGState()

    // 5. Vector glyph rendering for bold "UL" (#102D4C deep blue) via CoreText at exact pixel resolution
    let fontSize = topRect.width * (pixelSize <= 32 ? 0.58 : 0.54)
    let baseFont = NSFont.systemFont(ofSize: fontSize, weight: pixelSize <= 32 ? .heavy : .bold)
    let nsFont: NSFont
    if let roundedDesc = baseFont.fontDescriptor.withDesign(.rounded),
       let roundedFont = NSFont(descriptor: roundedDesc, size: fontSize) {
        nsFont = roundedFont
    } else {
        nsFont = baseFont
    }
    let ctFont = nsFont as CTFont

    let attrs: [NSAttributedString.Key: Any] = [
        kCTFontAttributeName as NSAttributedString.Key: ctFont,
        kCTForegroundColorAttributeName as NSAttributedString.Key: srgbColor(0x102D4C),
        kCTKernAttributeName as NSAttributedString.Key: -fontSize * 0.02,
    ]
    let attrStr = NSAttributedString(string: "UL", attributes: attrs)
    let line = CTLineCreateWithAttributedString(attrStr)
    let imageBounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])

    let drawX = topRect.midX - imageBounds.width / 2 - imageBounds.origin.x
    let drawY = topRect.midY - imageBounds.height / 2 - imageBounds.origin.y

    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: drawX, y: drawY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        fatalError("Failed to create CGImage for \(pixelSize)x\(pixelSize)")
    }
    return cgImage
}

// Complete Apple-standard macOS icon slots (16, 32, 64, 128, 256, 512, 1024px across 1x @72dpi & @2x @144dpi)
// Encoded via Apple's native ImageIO "com.apple.icns" destination so TOC and Retina @2x DPI metadata are 100% canonical.
let iconEntries: [(pointSize: Int, scale: Int)] = [
    (16, 1),    // 16x16   (16pt @1x, 72 DPI)
    (16, 2),    // 32x32   (16pt @2x, 144 DPI)
    (32, 1),    // 32x32   (32pt @1x, 72 DPI)
    (32, 2),    // 64x64   (32pt @2x, 144 DPI)
    (128, 1),   // 128x128 (128pt @1x, 72 DPI)
    (128, 2),   // 256x256 (128pt @2x, 144 DPI)
    (256, 1),   // 256x256 (256pt @1x, 72 DPI)
    (256, 2),   // 512x512 (256pt @2x, 144 DPI)
    (512, 1),   // 512x512 (512pt @1x, 72 DPI)
    (512, 2),   // 1024x1024 (512pt @2x, 144 DPI)
]

try FileManager.default.createDirectory(at: outputICNS.deletingLastPathComponent(), withIntermediateDirectories: true)

var renderedByPixels: [Int: CGImage] = [:]
guard let dest = CGImageDestinationCreateWithURL(
    outputICNS as CFURL,
    "com.apple.icns" as CFString,
    iconEntries.count,
    nil
) else {
    fatalError("Failed to create ICNS destination at \(outputICNS.path)")
}

for entry in iconEntries {
    let px = entry.pointSize * entry.scale
    let cgImage = renderedByPixels[px] ?? {
        let img = renderVectorIconCGImage(pixelSize: px)
        renderedByPixels[px] = img
        return img
    }()
    let dpi = entry.scale == 2 ? 144 : 72
    let props: [CFString: Any] = [
        kCGImagePropertyDPIWidth: dpi,
        kCGImagePropertyDPIHeight: dpi,
    ]
    CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
}

guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to finalize ICNS at \(outputICNS.path)")
}
