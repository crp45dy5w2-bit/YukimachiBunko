// 開いた本と、その上に浮かぶ雪の結晶のアプリアイコン (1024x1024 PNG) を描く。
// 使い方: swift Tools/make_icon.swift <出力先.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// 背景：上は白、下はほんのり青い雪の日の空
let space = CGColorSpaceCreateDeviceRGB()
let bg = CGGradient(colorsSpace: space, colors: [
    CGColor(red: 1.00, green: 1.00, blue: 1.00, alpha: 1),
    CGColor(red: 0.86, green: 0.90, blue: 0.96, alpha: 1),
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])

// 小さな雪の粒
var seed: UInt64 = 7
func rnd() -> CGFloat {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
}
ctx.setFillColor(CGColor(red: 0.62, green: 0.68, blue: 0.78, alpha: 0.35))
for _ in 0..<26 {
    let x = rnd() * size, y = rnd() * size
    let dx = x - size / 2, dy = y - size / 2
    if dx * dx + dy * dy < 430 * 430 { continue } // 本と結晶にかぶらないように
    let r = 6 + rnd() * 10
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// 雪の結晶：6本の腕、それぞれに枝
let c = CGPoint(x: size / 2, y: 690)
let R: CGFloat = 205
let color = CGColor(red: 0.40, green: 0.50, blue: 0.66, alpha: 1)

func strokeArms(width: CGFloat, color: CGColor) {
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for i in 0..<6 {
        let a = CGFloat(i) * .pi / 3 + .pi / 2
        func p(_ d: CGFloat, _ ang: CGFloat) -> CGPoint {
            CGPoint(x: c.x + cos(ang) * d, y: c.y + sin(ang) * d)
        }
        ctx.move(to: c)
        ctx.addLine(to: p(R, a))
        // 枝：根元からの位置と長さ
        for (at, len) in [(0.42, 0.20), (0.64, 0.20), (0.84, 0.12)] as [(CGFloat, CGFloat)] {
            let base = p(R * at, a)
            for side in [-1.0, 1.0] as [CGFloat] {
                let ba = a + side * .pi / 3
                ctx.move(to: base)
                ctx.addLine(to: CGPoint(x: base.x + cos(ba) * R * len, y: base.y + sin(ba) * R * len))
            }
        }
    }
    ctx.strokePath()
}

// 薄い影 → 本体 → 中心の六角形
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
              color: CGColor(red: 0.25, green: 0.33, blue: 0.48, alpha: 0.25))
strokeArms(width: 24, color: color)
ctx.restoreGState()

let hex = CGMutablePath()
for i in 0..<6 {
    let a = CGFloat(i) * .pi / 3 + .pi / 2
    let pt = CGPoint(x: c.x + cos(a) * 40, y: c.y + sin(a) * 40)
    i == 0 ? hex.move(to: pt) : hex.addLine(to: pt)
}
hex.closeSubpath()
ctx.addPath(hex)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
ctx.fillPath()
ctx.addPath(hex)
ctx.setStrokeColor(color)
ctx.setLineWidth(16)
ctx.setLineJoin(.round)
ctx.strokePath()

// 開いた本（正面から見たところ）。ページには縦書きの行。
func pagePath(side: CGFloat, drop: CGFloat, spread: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let sx = size / 2
    let outer = sx + side * (352 + spread)
    p.move(to: CGPoint(x: sx, y: 170 - drop))
    p.addQuadCurve(to: CGPoint(x: outer, y: 205 - drop), control: CGPoint(x: sx + side * 190, y: 140 - drop))
    p.addLine(to: CGPoint(x: outer, y: 455 - drop))
    p.addQuadCurve(to: CGPoint(x: sx, y: 430 - drop), control: CGPoint(x: sx + side * 190, y: 500 - drop))
    p.closeSubpath()
    return p
}
let cover = CGColor(red: 0.40, green: 0.50, blue: 0.66, alpha: 1)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
              color: CGColor(red: 0.25, green: 0.33, blue: 0.48, alpha: 0.25))
for side in [-1.0, 1.0] as [CGFloat] {
    ctx.addPath(pagePath(side: side, drop: 26, spread: 14))
    ctx.setFillColor(cover)
    ctx.fillPath()
}
ctx.restoreGState()
for side in [-1.0, 1.0] as [CGFloat] {
    let page = pagePath(side: side, drop: 0, spread: 0)
    ctx.addPath(page)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillPath()
    // 縦書きの行
    ctx.saveGState()
    ctx.addPath(page)
    ctx.clip()
    ctx.setStrokeColor(CGColor(red: 0.62, green: 0.68, blue: 0.78, alpha: 0.9))
    ctx.setLineWidth(11)
    ctx.setLineCap(.round)
    var i = 0
    for x in stride(from: 70 as CGFloat, through: 300, by: 46) {
        let top: CGFloat = i % 3 == 1 ? 370 : 395
        let bottom: CGFloat = i == 2 ? 300 : 230
        ctx.move(to: CGPoint(x: size / 2 + side * x, y: top))
        ctx.addLine(to: CGPoint(x: size / 2 + side * x, y: bottom))
        i += 1
    }
    ctx.strokePath()
    ctx.restoreGState()
    ctx.addPath(page)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(14)
    ctx.setLineJoin(.round)
    ctx.strokePath()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
