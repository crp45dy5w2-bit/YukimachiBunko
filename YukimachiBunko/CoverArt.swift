import Foundation
import CoreText
import AppKit

/// 表紙。カバーを外した文庫本の表紙のように、
/// クリーム色の紙に二重の枠と飾り、真ん中に題名の札（題簽）、その左に作家名、下に猫のマーク。
enum CoverArt {
    static func draw(_ work: Work, in ctx: CGContext, rect: CGRect, night: Bool) {
        // 色
        let paper = night ? CGColor(red: 0.16, green: 0.18, blue: 0.25, alpha: 1)
                          : CGColor(red: 0.965, green: 0.945, blue: 0.895, alpha: 1)
        let label = night ? CGColor(red: 0.20, green: 0.22, blue: 0.30, alpha: 1)
                          : CGColor(red: 0.985, green: 0.975, blue: 0.945, alpha: 1)
        let line = night ? CGColor(red: 0.62, green: 0.60, blue: 0.55, alpha: 1)
                         : CGColor(red: 0.56, green: 0.48, blue: 0.38, alpha: 1)
        let ink = night ? CGColor(red: 0.88, green: 0.86, blue: 0.80, alpha: 1)
                        : CGColor(red: 0.22, green: 0.19, blue: 0.16, alpha: 1)

        // 文庫本の形（縦横比 105:148）を、範囲の真ん中に
        var h = rect.height * 0.94
        var w = h * 105 / 148
        if w > rect.width * 0.92 { w = rect.width * 0.92; h = w * 148 / 105 }
        let book = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
        let u = w / 100   // 表紙の幅の 1/100 を単位にする

        ctx.saveGState()
        // 紙と影
        ctx.setShadow(offset: CGSize(width: 0, height: -u * 0.8), blur: u * 3,
                      color: CGColor(gray: 0, alpha: night ? 0.45 : 0.18))
        ctx.setFillColor(paper)
        ctx.fill(book)
        ctx.restoreGState()

        // 二重の枠と、そのあいだの飾り（小さな雪の結晶を並べる）
        let outer = book.insetBy(dx: u * 5, dy: u * 5)
        let inner = book.insetBy(dx: u * 10, dy: u * 10)
        ctx.setStrokeColor(line)
        ctx.setLineWidth(max(1, u * 0.7))
        ctx.stroke(outer)
        ctx.setLineWidth(max(0.6, u * 0.3))
        ctx.stroke(outer.insetBy(dx: u * 1.1, dy: u * 1.1))
        ctx.stroke(inner.insetBy(dx: -u * 1.1, dy: -u * 1.1))
        ctx.setLineWidth(max(1, u * 0.7))
        ctx.stroke(inner)
        drawBorderOrnaments(ctx, outer: outer, inner: inner, u: u, color: line)

        // 下のほう：猫のマークと「雪町文庫」の位置（題名と作者名がここにかからないように先に決める）
        let nameSize = u * 3.4
        let nameY = inner.minY + u * 6
        let catH = u * 12
        let catTop = nameY + nameSize * 1.4 + catH

        // 作者名の大きさ
        let authorSize = max(u * 3.6, u * 4.2)
        let authorText = work.author.replacingOccurrences(of: " ", with: "\u{2002}")
        let authorAdvance = authorSize * 1.1
        let authorLen = CGFloat(authorText.count) * authorAdvance

        // 題簽（題名の札）：上のほう、左右の真ん中
        let title = work.title
        var titleSize = min(u * 8.5, max(u * 4.5, inner.height * 0.5 / CGFloat(max(title.count, 1)) / 1.15))
        // 札の下に作者名が入るだけの場所を残す
        let labelTopY = inner.maxY - u * 8
        let maxLabelH = labelTopY - catTop - u * 6 - min(authorLen, inner.height * 0.22) - u * 5
        let maxLen = max(titleSize * 2, min(inner.height * 0.52, maxLabelH - u * 9))
        // 1列に収まる題名は、字を少し小さくしてでも1列にする（銀河鉄／道の夜 のように割れないように）
        if title.count <= 16 {
            while titleSize > u * 4.5,
                  columns(for: title, size: titleSize, bold: true, kern: titleSize * 0.15, maxLength: maxLen).0 > 1 {
                titleSize *= 0.94
            }
        }
        let (cols, textLen, colW) = columns(for: title, size: titleSize, bold: true, kern: titleSize * 0.15, maxLength: maxLen)
        // 札は短い題名でも細長く。題名は札の中で上下の真ん中に
        let len = min(max(textLen, inner.height * 0.30), maxLen)
        let labelW = CGFloat(cols) * colW + u * 6
        let labelH = len + u * 9
        let labelRect = CGRect(x: inner.midX - labelW / 2, y: labelTopY - labelH, width: labelW, height: labelH)
        ctx.setFillColor(label)
        ctx.fill(labelRect)
        ctx.setStrokeColor(line)
        ctx.setLineWidth(max(1, u * 0.6))
        ctx.stroke(labelRect)
        ctx.setLineWidth(max(0.6, u * 0.25))
        ctx.stroke(labelRect.insetBy(dx: u * 1.2, dy: u * 1.2))
        drawVerticalCentered(title, size: titleSize, bold: true, kern: titleSize * 0.15, color: ink,
                             centerX: labelRect.midX, top: labelRect.maxY - u * 4.5 - (len - textLen) / 2,
                             length: textLen, ctx: ctx)

        // 副題は札の右に小さく
        if !work.subtitle.isEmpty {
            let subSize = authorSize * 0.85
            let (sCols, sLen, sColW) = columns(for: work.subtitle, size: subSize, bold: false, kern: 0, maxLength: len)
            drawVerticalCentered(work.subtitle, size: subSize, bold: false, kern: 0, color: ink,
                                 centerX: labelRect.maxX + u * 1.5 + CGFloat(sCols) * sColW / 2,
                                 top: labelRect.maxY - u * 2, length: sLen, ctx: ctx)
        }

        // 作者名：札の下、左右の真ん中
        let authorTop = labelRect.minY - u * 5
        let (_, aLen, _) = columns(for: authorText, size: authorSize, bold: false, kern: authorSize * 0.1,
                                   maxLength: max(authorAdvance, authorTop - catTop - u * 4))
        drawVerticalCentered(authorText, size: authorSize, bold: false, kern: authorSize * 0.1, color: ink,
                             centerX: inner.midX, top: authorTop, length: aLen, ctx: ctx)

        // 猫のマークと「雪町文庫」
        drawHorizontal("雪町文庫", size: nameSize, kern: nameSize * 0.5, color: ink,
                       center: CGPoint(x: inner.midX, y: nameY), ctx: ctx)
        if let cat = catMask {
            let aspect = CGFloat(cat.width) / CGFloat(cat.height)
            let catRect = CGRect(x: inner.midX - catH * aspect / 2, y: nameY + nameSize * 1.4,
                                 width: catH * aspect, height: catH)
            ctx.saveGState()
            ctx.clip(to: catRect, mask: cat)
            ctx.setFillColor(ink)
            ctx.fill(catRect)
            ctx.restoreGState()
        }
    }

    // MARK: - 部品

    /// 何列に分かれるかと、1列の長さ。実際に組んでみて数える（禁則で列が増えることがあるので）。
    /// 返すのは（列の数、1列の長さ、列と列の間隔）
    static func columns(for text: String, size: CGFloat, bold: Bool, kern: CGFloat, maxLength: CGFloat) -> (Int, CGFloat, CGFloat) {
        let advance = size + kern
        let perCol = max(1, Int(maxLength / advance))
        let len = CGFloat(min(max(1, text.count), perCol)) * advance
        let fs = CTFramesetterCreateWithAttributedString(verticalString(text, size: size, bold: bold, kern: kern,
                                                                        columnWidth: size * 1.5))
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0),
                                             CGPath(rect: frameRect(CGRect(x: 0, y: 0, width: 100_000, height: len), size: size),
                                                    transform: nil),
                                             Typesetter.frameAttributes)
        let lines = CTFrameGetLines(frame) as! [CTLine]
        let cols = max(1, lines.count)
        // 列の間隔は、実際に組んだ行の位置から測る（1列だけのときは字の高さから）
        var pitch = size * 1.5
        if lines.count >= 2 {
            var origins = [CGPoint](repeating: .zero, count: 2)
            CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 2), &origins)
            pitch = abs(origins[0].x - origins[1].x)
        } else if let l = lines.first {
            var a: CGFloat = 0, d: CGFloat = 0, g: CGFloat = 0
            _ = CTLineGetTypographicBounds(l, &a, &d, &g)
            pitch = max(pitch, a + d + g)
        }
        return (cols, len, pitch)
    }

    /// 縦書きは上から始まるので、下にだけ少し伸ばして、最後の字が切れないようにする
    static func frameRect(_ rect: CGRect, size: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: rect.minY - size, width: rect.width, height: rect.height + size)
    }

    static func verticalString(_ text: String, size: CGFloat, bold: Bool, kern: CGFloat,
                               columnWidth: CGFloat) -> NSAttributedString {
        var lh = columnWidth
        let f = MemoryLayout<CGFloat>.size
        let style: CTParagraphStyle = withUnsafeBytes(of: &lh) { p in
            let s = [CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: f, value: p.baseAddress!),
                     CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: f, value: p.baseAddress!)]
            return CTParagraphStyleCreate(s, s.count)
        }
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): Typesetter.font(size: size, bold: bold),
            NSAttributedString.Key(kCTVerticalFormsAttributeName as String): true,
            NSAttributedString.Key(kCTLanguageAttributeName as String): "ja",
            NSAttributedString.Key(kCTKernAttributeName as String): kern,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        return NSAttributedString(string: text, attributes: attrs)
    }

    /// 縦書きで、上から書く（列の幅は columnWidth、右の列から）
    static func drawVertical(_ text: String, size: CGFloat, bold: Bool, kern: CGFloat, color: CGColor,
                             in rect: CGRect, columnWidth: CGFloat, ctx: CGContext) {
        let fs = CTFramesetterCreateWithAttributedString(
            // 行の高さは測ったときと同じにする（columnWidth はその結果の、実際の列の間隔）
            verticalString(text, size: size, bold: bold, kern: kern, columnWidth: size * 1.5))
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0),
                                             CGPath(rect: frameRect(rect, size: size)
                                                        // 列は右から並ぶので、左に少し余裕を足す（ちょうどの幅だと最後の列が入らない）
                                                        .insetBy(dx: -columnWidth * 0.3, dy: 0)
                                                        .offsetBy(dx: -columnWidth * 0.3, dy: 0),
                                                    transform: nil),
                                             Typesetter.frameAttributes)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setFillColor(color)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    /// 縦書きを、列のまとまりが centerX を中心に来るように描く（top から下へ length ぶん）。
    /// 列の位置は実際に組んだ行の位置から求めるので、字が左右どちらかに寄らない。
    static func drawVerticalCentered(_ text: String, size: CGFloat, bold: Bool, kern: CGFloat, color: CGColor,
                                     centerX: CGFloat, top: CGFloat, length: CGFloat, ctx: CGContext) {
        let fs = CTFramesetterCreateWithAttributedString(
            verticalString(text, size: size, bold: bold, kern: kern, columnWidth: size * 1.5))
        let wide: CGFloat = 4000
        let rect = frameRect(CGRect(x: centerX - wide / 2, y: top - length, width: wide, height: length), size: size)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0),
                                             CGPath(rect: rect, transform: nil), Typesetter.frameAttributes)
        let n = CFArrayGetCount(CTFrameGetLines(frame))
        guard n > 0 else { return }
        var origins = [CGPoint](repeating: .zero, count: n)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: n), &origins)
        // 縦書きの行の基準線は字の真ん中を通るので、最初と最後の列の真ん中を中心に合わせる
        let mid = rect.minX + (origins[0].x + origins[n - 1].x) / 2
        ctx.saveGState()
        ctx.translateBy(x: centerX - mid, y: 0)
        ctx.textMatrix = .identity
        ctx.setFillColor(color)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    static func drawHorizontal(_ text: String, size: CGFloat, kern: CGFloat, color: CGColor,
                               center: CGPoint, ctx: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): Typesetter.font(size: size, bold: false),
            NSAttributedString.Key(kCTKernAttributeName as String): kern,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        let width = CTLineGetTypographicBounds(line, nil, nil, nil) - Double(kern)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setFillColor(color)
        ctx.textPosition = CGPoint(x: center.x - CGFloat(width) / 2, y: center.y - size * 0.35)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// 枠のあいだに、小さな雪の結晶を等間隔に並べる
    static func drawBorderOrnaments(_ ctx: CGContext, outer: CGRect, inner: CGRect, u: CGFloat, color: CGColor) {
        let band = CGRect(x: (outer.minX + inner.minX) / 2, y: (outer.minY + inner.minY) / 2,
                          width: (outer.maxX + inner.maxX) / 2 - (outer.minX + inner.minX) / 2,
                          height: (outer.maxY + inner.maxY) / 2 - (outer.minY + inner.minY) / 2)
        let step = u * 4.2
        let r = u * 1.0
        ctx.setStrokeColor(color)
        ctx.setLineWidth(max(0.5, u * 0.28))
        ctx.setLineCap(.round)
        func star(_ p: CGPoint) {
            for i in 0..<3 {
                let a = CGFloat(i) * .pi / 3 + .pi / 2
                ctx.move(to: CGPoint(x: p.x - cos(a) * r, y: p.y - sin(a) * r))
                ctx.addLine(to: CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r))
            }
        }
        func edge(from a: CGPoint, to b: CGPoint) {
            let len = hypot(b.x - a.x, b.y - a.y)
            let n = max(1, Int((len / step).rounded()))
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n)
                star(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        edge(from: CGPoint(x: band.minX, y: band.maxY), to: CGPoint(x: band.maxX, y: band.maxY))
        edge(from: CGPoint(x: band.minX, y: band.minY), to: CGPoint(x: band.maxX, y: band.minY))
        edge(from: CGPoint(x: band.minX, y: band.minY), to: CGPoint(x: band.minX, y: band.maxY))
        edge(from: CGPoint(x: band.maxX, y: band.minY), to: CGPoint(x: band.maxX, y: band.maxY))
        ctx.strokePath()
    }

    /// 猫のマークを「線のところだけ塗る型」にしたもの（昼も夜もその時の色で塗れるように）。
    /// clip(to:mask:) に灰色の画像を渡すと 白＝塗る なので、線が白になるよう白黒を逆にしておく。
    static let catMask: CGImage? = {
        guard let img = NSImage(named: "CatMark") ?? loadFallback(),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width, h = cg.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = c.data else { return nil }
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: c.bytesPerRow * h)
        for i in 0..<(c.bytesPerRow * h) { px[i] = 255 &- px[i] }
        return c.makeImage()
    }()

    /// 画面の外で試すとき用（アセットがないとき）
    private static func loadFallback() -> NSImage? {
        if let p = ProcessInfo.processInfo.environment["CATMARK_PATH"] { return NSImage(contentsOfFile: p) }
        return nil
    }
}
