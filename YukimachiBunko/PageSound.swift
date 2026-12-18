import AVFoundation

/// ページをめくる「さらっ」という紙の音。その場で合成する。
final class PageSound {
    static let shared = PageSound()
    static let mutedKey = "muted"

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var sr: Double { format.sampleRate }
    private let player = AVAudioPlayerNode()
    private var buffers: [AVAudioPCMBuffer] = []

    private init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.2
        // 少しずつ違う音を何種類か
        buffers = (0..<5).map { _ in buffer(from: makeRustle()) }
        start()
    }

    private func start() {
        do {
            try engine.start()
            player.play()
        } catch {
            NSLog("YukimachiBunko: page sound start failed: \(error)")
        }
    }

    func play() {
        if UserDefaults.standard.bool(forKey: Self.mutedKey) { return }
        if !engine.isRunning { start() }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffers.randomElement()!, at: nil, options: .interrupts)
    }

    /// 紙がこすれる音：ふくらんでしぼむ「さーっ」に、紙の端がはじける小さな音を少し。
    private func makeRustle() -> [Float] {
        let duration = Double.random(in: 0.22...0.30)
        let n = Int(sr * duration)
        var out = [Float](repeating: 0, count: n)
        var swish = Biquad.bandpass(f: .random(in: 2600...3600), q: 0.7, sr: sr)
        var body = Biquad.bandpass(f: .random(in: 700...1000), q: 0.8, sr: sr)
        var flick = Biquad.bandpass(f: 4500, q: 2, sr: sr)
        let peakAt = duration * .random(in: 0.25...0.4)

        for i in 0..<n {
            let t = Double(i) / sr
            let w = Double.random(in: -1...1)
            // ゆっくり立ち上がって、ゆっくり消える
            let env = t < peakAt
                ? pow(t / peakAt, 1.5)
                : exp(-(t - peakAt) * 14)
            // 紙のこすれ（細かくざらつく）
            let grain = 0.7 + 0.3 * sin(2 * .pi * 90 * t + w * 0.5)
            var s = swish.process(w * env * grain) * 0.8 + body.process(w * env) * 0.35
            // 終わりぎわに紙の端が「ぱさっ」
            let ft = t - peakAt * 1.6
            s += flick.process(ft > 0 ? w * exp(-ft * 120) : 0) * 0.25
            out[i] = Float(s)
        }
        // 正規化と、最後をなめらかに消す
        let m = out.map { abs($0) }.max() ?? 1
        let fade = Int(sr * 0.01)
        return out.enumerated().map { i, v in v / m * 0.6 * min(1, Float(n - i) / Float(fade)) }
    }

    private func buffer(from samples: [Float]) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        b.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            b.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        return b
    }
}

/// 特定の高さの音だけを通すフィルタ（バンドパス）。
struct Biquad {
    private var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    static func bandpass(f: Double, q: Double, sr: Double) -> Biquad {
        let w0 = 2 * Double.pi * f / sr
        let alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        var bq = Biquad()
        bq.b0 = alpha / a0
        bq.b1 = 0
        bq.b2 = -alpha / a0
        bq.a1 = -2 * cos(w0) / a0
        bq.a2 = (1 - alpha) / a0
        return bq
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}
