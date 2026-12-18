import SwiftUI

enum Weather: String {
    case snow, rain
}

/// 降ってくるもの（雪・雨・水しぶき）の状態。描画のたびに少しずつ動かす。
final class SnowField {
    struct Flake {
        var x: CGFloat
        var y: CGFloat
        var radius: CGFloat
        var speed: CGFloat
        var phase: CGFloat
        var sway: CGFloat
        var swaySpeed: CGFloat
        var alpha: CGFloat
    }

    struct Drop {
        var x: CGFloat
        var y: CGFloat
        var length: CGFloat
        var speed: CGFloat
        var alpha: CGFloat
        /// この高さまで落ちたら、しぶきになって消える
        var ground: CGFloat
    }

    struct Splash {
        var x: CGFloat
        var y: CGFloat
        var age: CGFloat
        var alpha: CGFloat
    }

    /// いまの天気と、自動で降らせるかどうか（画面から毎フレーム渡される）
    var weather: Weather = .snow
    var autoFall = false

    /// 雨の傾き（右へ流れる量）
    let wind: CGFloat = 0.10
    static let splashLife: CGFloat = 0.32

    private(set) var flakes: [Flake] = []
    private(set) var drops: [Drop] = []
    private(set) var splashes: [Splash] = []
    private var pendingFlakes = 0
    private var pendingDrops = 0
    private var autoCarry: CGFloat = 0
    private var lastTime: Date?

    /// ページをめくったとき
    func pageBurst() {
        switch weather {
        case .snow: pendingFlakes += 8
        case .rain: pendingDrops += 18
        }
    }

    /// キーを押したとき
    func keyBurst(newline: Bool) {
        switch weather {
        case .snow: pendingFlakes += newline ? 6 : 2
        case .rain: pendingDrops += newline ? 14 : 4
        }
    }

    func step(to now: Date, size: CGSize) {
        let dt = CGFloat(min(now.timeIntervalSince(lastTime ?? now), 1.0 / 20.0))
        lastTime = now

        // 自動モード：1秒あたり 雪なら7粒、雨なら55粒
        if autoFall {
            autoCarry += dt * (weather == .snow ? 7 : 55)
            let n = Int(autoCarry)
            autoCarry -= CGFloat(n)
            if weather == .snow { pendingFlakes += n } else { pendingDrops += n }
        }

        spawnFlakes(width: size.width)
        spawnDrops(size: size)

        for i in flakes.indices {
            flakes[i].y += flakes[i].speed * dt
            flakes[i].phase += flakes[i].swaySpeed * dt
        }
        flakes.removeAll { $0.y > size.height + 10 }

        for i in drops.indices {
            drops[i].y += drops[i].speed * dt
            drops[i].x += drops[i].speed * wind * dt
        }
        for d in drops where d.y >= d.ground && splashes.count < 400 {
            splashes.append(Splash(x: d.x, y: d.ground, age: 0, alpha: d.alpha))
        }
        drops.removeAll { $0.y >= $0.ground }

        for i in splashes.indices { splashes[i].age += dt }
        splashes.removeAll { $0.age > Self.splashLife }
    }

    private func spawnFlakes(width: CGFloat) {
        for _ in 0..<pendingFlakes where flakes.count < 700 {
            let r = CGFloat.random(in: 1.4...3.6)
            flakes.append(Flake(
                x: .random(in: 0...width),
                y: .random(in: -40 ... -4),
                radius: r,
                speed: 28 + r * 14 + .random(in: 0...18),   // 大きい粒ほど少し速く
                phase: .random(in: 0...(.pi * 2)),
                sway: .random(in: 6...22),
                swaySpeed: .random(in: 0.6...1.6),
                alpha: .random(in: 0.45...0.85)
            ))
        }
        pendingFlakes = 0
    }

    private func spawnDrops(size: CGSize) {
        for _ in 0..<pendingDrops where drops.count < 900 {
            drops.append(Drop(
                // 右に流れるぶん、左の外側からも降らせる
                x: .random(in: -size.height * wind ... size.width),
                y: .random(in: -80 ... -10),
                length: .random(in: 14...28),
                speed: .random(in: 750...1050),
                alpha: .random(in: 0.18...0.42),
                ground: size.height * .random(in: 0.80...0.99)
            ))
        }
        pendingDrops = 0
    }
}

struct SnowView: View {
    let field: SnowField
    let weather: Weather
    let autoFall: Bool
    var night = false

    private var ink: Color { Palette(night: night).rain }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                field.weather = weather
                field.autoFall = autoFall
                field.step(to: timeline.date, size: size)

                // 雪
                let fadeStart = size.height * 0.72
                let snowColor = Palette(night: night).snow
                for f in field.flakes {
                    // 町並みのあたりで溶けるように消える
                    var a = f.alpha
                    if f.y > fadeStart {
                        a *= max(0, 1 - (f.y - fadeStart) / (size.height - fadeStart))
                    }
                    let x = f.x + sin(f.phase) * f.sway
                    let rect = CGRect(x: x - f.radius, y: f.y - f.radius, width: f.radius * 2, height: f.radius * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(snowColor.opacity(a)))
                }

                // 雨（細い線）
                for d in field.drops {
                    var p = Path()
                    p.move(to: CGPoint(x: d.x - d.length * field.wind, y: d.y - d.length))
                    p.addLine(to: CGPoint(x: d.x, y: d.y))
                    ctx.stroke(p, with: .color(ink.opacity(d.alpha)),
                               style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                }

                // 水しぶき（広がりながら消える小さな輪）
                for s in field.splashes {
                    let k = s.age / SnowField.splashLife
                    let w = 3 + k * 22
                    let rect = CGRect(x: s.x - w / 2, y: s.y - w * 0.14, width: w, height: w * 0.28)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(ink.opacity(s.alpha * (1 - k) * 1.2)),
                               lineWidth: 0.9)
                }
            }
        }
    }
}
