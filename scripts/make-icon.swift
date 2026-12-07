// Generates packaging/AppIcon.icns from Core Graphics shapes.
// Usage: swift scripts/make-icon.swift packaging/AppIcon.icns
// Set ICON_KEEP_PNG_DIR to also keep the iconset PNGs for inspection.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 1024

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
    CGColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawBackground(in ctx: CGContext) {
    let background = roundedPath(CGRect(x: 40, y: 40, width: 944, height: 944), 210)
    ctx.saveGState()
    ctx.addPath(background)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [color(15, 110, 110), color(10, 79, 79)] as CFArray,
        locations: [0, 1]
    )
    if let gradient {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 984),
            end: CGPoint(x: 0, y: 40),
            options: []
        )
    }
    ctx.restoreGState()
}

func drawChart(in ctx: CGContext) {
    // Three bars rising from a common baseline (translucent white).
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.35))
    let heights: [CGFloat] = [220, 340, 470]
    for (index, height) in heights.enumerated() {
        let rect = CGRect(x: 210 + CGFloat(index) * 215, y: 210, width: 150, height: height)
        ctx.addPath(roundedPath(rect, 36))
        ctx.fillPath()
    }

    // Rising line graph (solid white) with node dots, above the bars.
    let points = [
        CGPoint(x: 250, y: 560),
        CGPoint(x: 400, y: 640),
        CGPoint(x: 560, y: 600),
        CGPoint(x: 770, y: 800)
    ]
    ctx.setStrokeColor(color(255, 255, 255))
    ctx.setLineWidth(56)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: points[0])
    for point in points.dropFirst() { ctx.addLine(to: point) }
    ctx.strokePath()
    ctx.setFillColor(color(255, 255, 255))
    for point in points {
        ctx.fillEllipse(in: CGRect(x: point.x - 46, y: point.y - 46, width: 92, height: 92))
    }
}

func renderPNG(pixels: Int, to url: URL) throws {
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw CocoaError(.fileWriteUnknown)
    }
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(pixels) / canvas, y: CGFloat(pixels) / canvas)
    drawBackground(in: ctx)
    drawChart(in: ctx)
    guard let image = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

func run() throws {
    guard CommandLine.arguments.count == 2 else {
        FileHandle.standardError.write(Data("usage: make-icon.swift <output.icns>\n".utf8))
        exit(2)
    }
    let output = URL(fileURLWithPath: CommandLine.arguments[1])
    let work = FileManager.default.temporaryDirectory
        .appendingPathComponent("menustats-icon-\(ProcessInfo.processInfo.processIdentifier)")
    let iconset = work.appendingPathComponent("AppIcon.iconset")
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }

    for base in [16, 32, 128, 256, 512] {
        try renderPNG(pixels: base, to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
        try renderPNG(pixels: base * 2, to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
    }
    if let keep = ProcessInfo.processInfo.environment["ICON_KEEP_PNG_DIR"] {
        let keepURL = URL(fileURLWithPath: keep)
        try? FileManager.default.removeItem(at: keepURL)
        try FileManager.default.copyItem(at: iconset, to: keepURL)
    }

    let tool = Process()
    tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    tool.arguments = ["-c", "icns", iconset.path, "-o", output.path]
    try tool.run()
    tool.waitUntilExit()
    guard tool.terminationStatus == 0 else { exit(tool.terminationStatus) }
}

do {
    try run()
} catch {
    FileHandle.standardError.write(Data("make-icon failed: \(error)\n".utf8))
    exit(1)
}
