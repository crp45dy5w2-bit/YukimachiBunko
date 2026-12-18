import SwiftUI

/// 毎回同じ町並みになるように、決まった種から作る乱数。
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// 画面下にうっすら見える影絵の町並み（奥と手前の2層）。
/// 画面下の影絵の町並み（奥と手前の2層）。
/// 昼は白い空にうっすら灰色の影、夜は紺の空に黒い影で、窓がうっすら灯る。
struct CityscapeView: View {
    var night = false

    /// 窓の灯り（あたたかい色）
    private let lamp = Color(red: 1.0, green: 0.82, blue: 0.52)

    var body: some View {
        Canvas { ctx, size in
            // 奥の町：高め・薄め。夜だけ、遠くの小さな窓がぽつぽつ灯る
            drawLayer(in: &ctx, size: size, seed: 11,
                      baseHeight: size.height * 0.10, extraHeight: size.height * 0.13,
                      widths: 50...130,
                      color: night ? Color(red: 0.10, green: 0.12, blue: 0.20) : Color(white: 0.0).opacity(0.045),
                      windows: false, farLights: night)
            // 手前の町：低め・濃いめ、窓あり
            drawLayer(in: &ctx, size: size, seed: 42,
                      baseHeight: size.height * 0.05, extraHeight: size.height * 0.09,
                      widths: 36...110,
                      color: night ? Color(red: 0.05, green: 0.06, blue: 0.11) : Color(white: 0.0).opacity(0.085),
                      windows: true, farLights: false)
        }
        .allowsHitTesting(false)
    }

    private func drawLayer(in ctx: inout GraphicsContext, size: CGSize, seed: UInt64,
                           baseHeight: CGFloat, extraHeight: CGFloat,
                           widths: ClosedRange<CGFloat>, color: Color,
                           windows: Bool, farLights: Bool) {
        var rng = SeededRandom(seed: seed)
        // 遠くの窓は別の乱数で決める（建物の形が昼と夜で変わらないように）
        var lightRng = SeededRandom(seed: seed &+ 1000)
        var buildings = Path()
        var windowRects: [(rect: CGRect, glow: Double)] = []
        let ground = size.height

        var x: CGFloat = -20
        while x < size.width + 20 {
            let w = CGFloat.random(in: widths, using: &rng)
            let h = baseHeight + CGFloat.random(in: 0...1, using: &rng) * extraHeight
            let top = ground - h
            buildings.addRect(CGRect(x: x, y: top, width: w, height: h))

            let roof = Int.random(in: 0..<10, using: &rng)
            switch roof {
            case 0, 1: // 三角屋根
                buildings.move(to: CGPoint(x: x - 2, y: top))
                buildings.addLine(to: CGPoint(x: x + w / 2, y: top - w * 0.35))
                buildings.addLine(to: CGPoint(x: x + w + 2, y: top))
                buildings.closeSubpath()
            case 2: // アンテナ
                let ax = x + w * CGFloat.random(in: 0.3...0.7, using: &rng)
                buildings.addRect(CGRect(x: ax, y: top - h * 0.35, width: 2, height: h * 0.35))
            case 3: // 屋上の小屋
                buildings.addRect(CGRect(x: x + w * 0.2, y: top - 12, width: w * 0.3, height: 12))
            case 4: // 給水塔
                let tx = x + w * 0.55
                buildings.addRect(CGRect(x: tx, y: top - 18, width: 14, height: 12))
                buildings.addRect(CGRect(x: tx + 2, y: top - 6, width: 2, height: 6))
                buildings.addRect(CGRect(x: tx + 10, y: top - 6, width: 2, height: 6))
            default:
                break
            }

            if windows {
                let cols = max(1, Int(w / 18))
                let rows = max(1, Int(h / 22))
                let cellW = w / CGFloat(cols)
                for r in 0..<rows {
                    for c in 0..<cols where Int.random(in: 0..<100, using: &rng) < 22 {
                        windowRects.append((CGRect(x: x + CGFloat(c) * cellW + cellW * 0.3,
                                                   y: top + 12 + CGFloat(r) * 22,
                                                   width: cellW * 0.4, height: 9),
                                            Double.random(in: 0.45...0.85, using: &lightRng)))
                    }
                }
            } else if farLights {
                let cols = max(1, Int(w / 14))
                let rows = max(1, Int(h / 18))
                let cellW = w / CGFloat(cols)
                for r in 0..<rows {
                    for c in 0..<cols where Int.random(in: 0..<100, using: &lightRng) < 9 {
                        windowRects.append((CGRect(x: x + CGFloat(c) * cellW + cellW * 0.35,
                                                   y: top + 10 + CGFloat(r) * 18,
                                                   width: cellW * 0.3, height: 6),
                                            Double.random(in: 0.2...0.4, using: &lightRng)))
                    }
                }
            }

            x += w + CGFloat.random(in: -6...4, using: &rng)
        }

        // 全部の建物をひとつの形として塗るので、重なりが濃くならない
        ctx.fill(buildings, with: .color(color))

        let visible = windowRects.filter { $0.rect.maxY < ground - 4 }
        if night {
            // ぼんやりした光のにじみ → 窓そのもの
            ctx.drawLayer { glow in
                glow.addFilter(.blur(radius: 7))
                for wnd in visible {
                    glow.fill(Path(wnd.rect.insetBy(dx: -4, dy: -4)), with: .color(lamp.opacity(wnd.glow * 0.45)))
                }
            }
            for wnd in visible {
                ctx.fill(Path(wnd.rect), with: .color(lamp.opacity(wnd.glow)))
            }
        } else {
            for wnd in visible {
                ctx.fill(Path(wnd.rect), with: .color(.white.opacity(0.9)))
            }
        }
    }
}
