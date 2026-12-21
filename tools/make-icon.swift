// Ledge 아이콘 생성: 어두운 둥근 사각형 위에 떠 있는 유리 알약(앱 칸 3개)과 아래 가장자리 선
import AppKit

func draw(_ px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)
    // 바탕: 100pt 여백 둔 squircle
    let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    ctx.saveGState(); base.addClip()
    NSGradient(colors: [NSColor(red: 0.16, green: 0.20, blue: 0.40, alpha: 1), NSColor(red: 0.42, green: 0.27, blue: 0.62, alpha: 1)])!
        .draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 55)
    ctx.restoreGState()
    // 가장자리 선(ledge)
    NSColor.white.withAlphaComponent(0.35).setFill()
    NSBezierPath(roundedRect: NSRect(x: 230, y: 250, width: 564, height: 14), xRadius: 7, yRadius: 7).fill()
    // 떠 있는 유리 알약 + 그림자
    let pill = NSRect(x: 200, y: 330, width: 624, height: 230)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 50, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.white.withAlphaComponent(0.28).setFill()
    NSBezierPath(roundedRect: pill, xRadius: 115, yRadius: 115).fill()
    ctx.restoreGState()
    NSColor.white.withAlphaComponent(0.55).setStroke()
    let st = NSBezierPath(roundedRect: pill.insetBy(dx: 2, dy: 2), xRadius: 113, yRadius: 113); st.lineWidth = 4; st.stroke()
    // 앱 칸 3개
    let cols = [NSColor(red: 1.0, green: 0.62, blue: 0.35, alpha: 1), NSColor(red: 0.40, green: 0.85, blue: 0.65, alpha: 1), NSColor(red: 0.45, green: 0.72, blue: 1.0, alpha: 1)]
    for (i, c) in cols.enumerated() {
        c.setFill()
        NSBezierPath(roundedRect: NSRect(x: 252 + CGFloat(i) * 188, y: 372, width: 146, height: 146), xRadius: 40, yRadius: 40).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let dir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for (name, px) in [("16", 16), ("16@2x", 32), ("32", 32), ("32@2x", 64), ("128", 128), ("128@2x", 256), ("256", 256), ("256@2x", 512), ("512", 512), ("512@2x", 1024)] {
    try! draw(px).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/icon_\(name.replacingOccurrences(of: "@2x", with: "")  == name ? "\(name)x\(name)" : "\(name.replacingOccurrences(of: "@2x", with: ""))x\(name.replacingOccurrences(of: "@2x", with: ""))@2x").png"))
}
