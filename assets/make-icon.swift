// 產生 App 圖示：swift assets/make-icon.swift，輸出 assets/AppIcon.icns 和 assets/icon.png。
import AppKit

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

/// 以 1024×1024、左下角為原點的座標繪製。
func draw() {
    let ink = rgb(0x17324D), paper = rgb(0xFFF8EA), coral = rgb(0xFF6B4A), sun = rgb(0xFFC145)

    // 底板，依照 macOS 圖示格線留 100 的邊
    let base = rounded(100, 100, 824, 824, 185)
    NSGradient(starting: rgb(0x21486B), ending: ink)!.draw(in: base, angle: -90)

    // 取景框的四個角
    let frame = NSBezierPath()
    let (lo, hi, arm, r): (CGFloat, CGFloat, CGFloat, CGFloat) = (222, 802, 128, 56)
    for (x, y, dx, dy) in [(lo, lo, 1, 1), (hi, lo, -1, 1), (hi, hi, -1, -1), (lo, hi, 1, -1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
        frame.move(to: NSPoint(x: x, y: y + dy * arm))
        frame.line(to: NSPoint(x: x, y: y + dy * r))
        frame.curve(to: NSPoint(x: x + dx * r, y: y),
                    controlPoint1: NSPoint(x: x, y: y + dy * r * 0.45),
                    controlPoint2: NSPoint(x: x + dx * r * 0.45, y: y))
        frame.line(to: NSPoint(x: x + dx * arm, y: y))
    }
    frame.lineWidth = 40
    frame.lineCapStyle = .round
    paper.setStroke()
    frame.stroke()

    // 剪貼板
    paper.setFill()
    rounded(342, 296, 340, 416, 44).fill()

    // 板上夾的圖片：太陽和山
    let photo = rounded(384, 340, 256, 268, 22)
    rgb(0xBFE3EA).setFill()
    photo.fill()
    NSGraphicsContext.saveGraphicsState()
    photo.addClip()
    sun.setFill()
    NSBezierPath(ovalIn: NSRect(x: 546, y: 506, width: 62, height: 62)).fill()
    for (color, points) in [(rgb(0x3E8E9E), [(500, 330), (586, 474), (700, 330)]),
                            (ink, [(350, 330), (478, 530), (606, 330)])] as [(NSColor, [(CGFloat, CGFloat)])] {
        let hill = NSBezierPath()
        hill.move(to: NSPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() { hill.line(to: NSPoint(x: p.0, y: p.1)) }
        hill.close()
        color.setFill()
        hill.fill()
    }
    NSGraphicsContext.restoreGraphicsState()

    // 夾子
    coral.setFill()
    rounded(462, 692, 100, 76, 38).fill()
    rounded(418, 652, 188, 76, 26).fill()
    paper.setFill()
    NSBezierPath(ovalIn: NSRect(x: 498, y: 716, width: 28, height: 28)).fill()
}

func png(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        .retagging(with: .sRGB)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = AffineTransform(scale: CGFloat(size) / 1024)
    (scale as NSAffineTransform).concat()
    draw()
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("ShotClip-\(getpid()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try png(points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let iconutil = try Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"),
    arguments: ["-c", "icns", iconset.path, "-o", assets.appendingPathComponent("AppIcon.icns").path])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
try png(256).write(to: assets.appendingPathComponent("icon.png"))
exit(iconutil.terminationStatus)
