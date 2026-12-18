import AVFoundation

/// 雨のときに流すBGM：ずっと続く小雨の音 ＋ ときどき「ぽちょん」と落ちる水滴の音。
/// どちらもその場で合成する。音声ファイルは使わない。
final class Ambience {
    static let shared = Ambience()

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var sr: Double { format.sampleRate }

    private let rainPlayer = AVAudioPlayerNode()
    private let dripPlayers = [AVAudioPlayerNode(), AVAudioPlayerNode(), AVAudioPlayerNode()]
    private var nextDrip = 0

    private var rainBuffer: AVAudioPCMBuffer!
    private var dripBuffers: [AVAudioPCMBuffer] = []

    private var prepared = false
    private var active = false
    private var target: Float = 0
    private var rampTimer: Timer?
    private var dripTimer: Timer?

    /// 小雨の音の大きさ
    private let rainVolume: Float = 0.3

    init() {}

    /// 雨のときだけ鳴らす。ミュート中は鳴らさない。切り替えはふわっとフェードする。
    func update(rain: Bool, muted: Bool) {
        let on = rain && !muted
        if on { prepareIfNeeded() }
        guard prepared else { return }

        active = on
        target = on ? rainVolume : 0
        startRamp()
        dripTimer?.invalidate()
        if on { scheduleNextDrip() }
    }

    // MARK: - 準備

    private func prepareIfNeeded() {
        guard !prepared else { return }
        prepared = true

        engine.attach(rainPlayer)
        engine.connect(rainPlayer, to: engine.mainMixerNode, format: format)
        for p in dripPlayers {
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
        }

        rainBuffer = buffer(from: makeRain(seconds: 12))
        dripBuffers = [300.0, 350, 400, 460, 520].map { buffer(from: makeDrip(baseFreq: $0)) }

        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.restart() }

        restart()
    }

    /// エンジンを動かして、小雨をループで流し始める（音量は0から）
    private func restart() {
        do {
            try engine.start()
        } catch {
            NSLog("Yukimachi: ambience start failed: \(error)")
            return
        }
        rainPlayer.stop()
        rainPlayer.volume = active ? rainPlayer.volume : 0
        rainPlayer.scheduleBuffer(rainBuffer, at: nil, options: .loops)
        rainPlayer.play()
        dripPlayers.forEach { $0.play() }
    }

    // MARK: - フェードと水滴

    private func startRamp() {
        rampTimer?.invalidate()
        rampTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let v = self.rainPlayer.volume
            var nv = v + (self.target - v) * 0.06
            if abs(self.target - nv) < 0.003 {
                nv = self.target
                t.invalidate()
            }
            self.rainPlayer.volume = nv
        }
    }

    private func scheduleNextDrip() {
        dripTimer = Timer.scheduledTimer(withTimeInterval: .random(in: 0.9...3.6), repeats: false) { [weak self] _ in
            guard let self, self.active else { return }
            if !self.engine.isRunning { self.restart() }
            let p = self.dripPlayers[self.nextDrip]
            self.nextDrip = (self.nextDrip + 1) % self.dripPlayers.count
            p.volume = .random(in: 0.12...0.30)
            p.scheduleBuffer(self.dripBuffers.randomElement()!, at: nil, options: .interrupts)
            if !p.isPlaying { p.play() }
            self.scheduleNextDrip()
        }
    }

    // MARK: - 音づくり

    /// 小雨：「ぽつ、ぽつ」と一粒ずつ聞こえる雨音が主役。
    /// うしろに、やわらかい「サーッ」を敷く。
    /// つなぎ目で音が途切れないよう、最後を最初に重ねてループさせる。
    /// 「サーッ」の大きさ（0.1でほぼ聞こえない、0.5で最初の版くらい）
    private let hissLevel = 0.28

    func makeRain(seconds: Double) -> [Float] {
        let n = Int(sr * seconds)
        let fade = Int(sr * 0.6)
        var x = [Double](repeating: 0, count: n + fade)

        // うしろの「サーッ」：ぽつぽつの邪魔をしない、やわらかい大きさで
        var hissMid = Biquad.bandpass(f: 1200, q: 0.5, sr: sr)
        var hissHigh = Biquad.bandpass(f: 4200, q: 0.7, sr: sr)
        // 遠くで細かくはじける粒（小さく、まばらに）
        var farTick = Biquad.bandpass(f: 2600, q: 3, sr: sr)
        let farTicksPerSecond = 14.0

        for i in 0..<x.count {
            let t = Double(i) / sr
            let w = Double.random(in: -1...1)
            // 強くなったり弱くなったり（ループの長さでちょうど1周する）
            let swell = 0.8 + 0.15 * sin(2 * .pi * t / seconds) + 0.05 * sin(2 * .pi * 3 * t / seconds)
            var s = (hissMid.process(w) * hissLevel + hissHigh.process(w) * hissLevel * 0.3) * swell

            var imp = 0.0
            if Double.random(in: 0..<1) < farTicksPerSecond / sr {
                imp = Double.random(in: 0.2...0.6) * (Bool.random() ? 1 : -1)
            }
            s += farTick.process(imp) * 0.35
            x[i] = s
        }

        // 近くの雨粒「ぽつ」：1秒に5〜6粒くらい、高さも強さもばらばらに
        let drops = Int(seconds * 5.5)
        for _ in 0..<drops {
            let start = Int.random(in: 0..<(n + fade - Int(sr * 0.1)))
            let f0 = Double.random(in: 900...2400)
            let amp = pow(Double.random(in: 0.25...1.0), 1.5)   // 小さい粒が多め
            let decay = Double.random(in: 60...110)
            let len = Int(sr * 0.08)
            var phase = 0.0
            for j in 0..<len {
                let t = Double(j) / sr
                // ほんの少し音程が上がる「ぽっ」
                let f = f0 * (1 + 0.35 * (1 - exp(-t * 120)))
                phase += 2 * .pi * f / sr
                let env = min(1, t / 0.0008) * exp(-t * decay)
                // 当たった瞬間の小さな「つ」
                let click = Double.random(in: -1...1) * exp(-t * 900) * 0.4
                x[start + j] += (sin(phase) * env + click) * amp
            }
        }

        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            if i < fade {
                let k = Double(i) / Double(fade)
                out[i] = Float(x[i] * sqrt(k) + x[n + i] * sqrt(1 - k))
            } else {
                out[i] = Float(x[i])
            }
        }
        return normalized(out, peak: 0.6, fadeTail: false)
    }

    /// 水滴：「ぽちょん」。音程が上がりながら消えて、少し響く。
    func makeDrip(baseFreq f0: Double) -> [Float] {
        let n = Int(sr * 0.6)
        var dry = [Double](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<Int(sr * 0.25) {
            let t = Double(i) / sr
            let f = f0 * (1 + 0.8 * (1 - exp(-t * 35)))
            phase += 2 * .pi * f / sr
            let env = min(1, t / 0.0015) * exp(-t * 22)
            dry[i] = sin(phase) * env
        }
        // 洞窟っぽい小さなこだま
        var out = dry
        for (delay, gain) in [(0.11, 0.28), (0.23, 0.12)] {
            let d = Int(sr * delay)
            for i in d..<n { out[i] += dry[i - d] * gain }
        }
        return normalized(out.map { Float($0) }, peak: 0.5, fadeTail: true)
    }

    // MARK: - 補助

    private func normalized(_ x: [Float], peak: Float, fadeTail: Bool) -> [Float] {
        let m = x.map { abs($0) }.max() ?? 1
        guard m > 0 else { return x }
        let fade = Int(sr * 0.01)
        return x.enumerated().map { i, v in
            let tail = fadeTail ? min(1, Float(x.count - i) / Float(fade)) : 1
            return v / m * peak * tail
        }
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
