import Foundation
import CoreText
import AppKit

/// 本を縦書きに組んで、ページに分けたもの
final class BookLayout: @unchecked Sendable {
    let text: NSAttributedString
    /// ページ。表紙があるときは 0 ページ目が表紙（長さ 0 の印）
    let pages: [CFRange]
    let size: CGSize
    let fontSize: CGFloat
    let cover: Work?
    /// 見出し（目次に使う）
    let headings: [Heading]

    init(text: NSAttributedString, pages: [CFRange], size: CGSize, fontSize: CGFloat, cover: Work?, headings: [Heading]) {
        self.headings = headings
        self.text = text
        self.pages = pages
        self.size = size
        self.fontSize = fontSize
        self.cover = cover
    }

    /// 表紙を開いているときの目印
    static let coverAnchor = -1

    /// その文字が入っているページ
    func page(containing index: Int) -> Int {
        if index < 0 { return 0 }
        for (i, r) in pages.enumerated() where r.length > 0 && index < r.location + r.length { return i }
        return max(0, pages.count - 1)
    }

    /// そのページの書き出し（しおりの一覧に出す）
    func excerpt(of page: Int, length: Int = 28) -> String {
        guard pages.indices.contains(page) else { return "" }
        if cover != nil && page == 0 { return "表紙" }
        let r = pages[page]
        let s = (text.string as NSString).substring(with: NSRange(location: r.location, length: min(r.length, length * 2)))
        let flat = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return String(flat.prefix(length))
    }

    /// そのページの目印（表紙なら coverAnchor）
    func anchor(of page: Int) -> Int {
        if cover != nil && page == 0 { return Self.coverAnchor }
        return pages[page].location
    }

    /// ページを描く（縦書き、右から左へ）
    func draw(page: Int, in ctx: CGContext, rect: CGRect, color: CGColor, night: Bool) {
        guard pages.indices.contains(page) else { return }
        if let cover, page == 0 {
            CoverArt.draw(cover, in: ctx, rect: rect, night: night)
            return
        }
        let r = pages[page]
        let sub = Typesetter.colored(text.attributedSubstring(from: NSRange(location: r.location, length: r.length)), color)
        let fs = CTFramesetterCreateWithAttributedString(sub)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setFillColor(color)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0),
                                             CGPath(rect: rect, transform: nil), Typesetter.frameAttributes)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }
}

/// 目次の1項目
struct Heading: Hashable {
    let title: String
    let level: Int       // 1: 大見出し / 2: 中見出し / 3: 小見出し
    let location: Int    // 本文の何文字目から
}

enum Typesetter {
    static let frameAttributes = [kCTFrameProgressionAttributeName: CTFrameProgression.rightToLeft.rawValue] as CFDictionary

    /// 1ページを組むときに切り出す長さ（1ページに入る字数より十分多く、長すぎない）
    static let chunkLength = 6000

    /// 列と列の間隔（文字の大きさに対する倍率）。ルビが入るぶん広め。
    static let lineFactor: CGFloat = 1.9

    /// 組んでページに分ける（時間がかかるので、裏で呼ぶ）
    static func layout(_ book: Book, fontSize: CGFloat, size: CGSize) -> BookLayout {
        let (text, breaks, headings) = attributed(book, fontSize: fontSize)
        let path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        // 表紙は 0 ページ目に、長さ 0 の印として入れる
        var pages: [CFRange] = book.work == nil ? [] : [CFRange(location: 0, length: 0)]
        var pos = 0
        let total = text.length
        while pos < total {
            // 長い文字列をまとめて組むと、縦書きの句読点の位置がくずれることがあるので、
            // 1ページぶんより少し多めの範囲だけを切り出して組む
            var window = min(total - pos, chunkLength)
            if let b = breaks.first(where: { $0 > pos && $0 < pos + window }) { window = b - pos }
            let sub = text.attributedSubstring(from: NSRange(location: pos, length: window))
            let fs = CTFramesetterCreateWithAttributedString(sub)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), path, frameAttributes)
            var len = CTFrameGetVisibleStringRange(frame).length
            if len <= 0 { len = 1 }   // 入りきらないほど大きい文字でも先へ進む
            pages.append(CFRange(location: pos, length: len))
            pos += len
        }
        if pages.isEmpty { pages = [CFRange(location: 0, length: 0)] }
        return BookLayout(text: text, pages: pages, size: size, fontSize: fontSize, cover: book.work, headings: headings)
    }

    /// 本を Core Text の文字列にする。改ページの位置も返す。
    static func attributed(_ book: Book, fontSize size: CGFloat) -> (NSAttributedString, [Int], [Heading]) {
        let out = NSMutableAttributedString()
        var breaks: [Int] = []
        var headings: [Heading] = []

        var paragraphs: [Paragraph] = []
        paragraphs += book.paragraphs

        for (i, p) in paragraphs.enumerated() {
            if p.pageBreak {
                breaks.append(out.length)
                continue
            }
            let scale: CGFloat = p.small ? 0.78 : 1
            let level = p.headingLevel
            if level > 0 {
                let t = p.runs.map(\.text).joined().trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { headings.append(Heading(title: t, level: level, location: out.length)) }
            }
            let headScale: CGFloat = [1, 1.55, 1.3, 1.12][level]
            let lineSize = size * scale * headScale
            let style = paragraphStyle(lineHeight: lineSize * lineFactor, indent: CGFloat(p.indent) * size * scale,
                                       bottom: p.bottom, raise: CGFloat(p.raise) * size * scale)
            for run in p.runs {
                let runScale = scale * [1, 1.55, 1.3, 1.12][run.heading]
                let bold = run.bold || run.heading > 0
                out.append(piece(run, size: size * runScale, bold: bold, style: style))
            }
            if i < paragraphs.count - 1 {
                out.append(NSAttributedString(string: "\n", attributes: base(size: lineSize, bold: false, style: style)))
            }
        }
        return (out, breaks, headings)
    }

    // MARK: - 部品

    static func font(size: CGFloat, bold: Bool) -> CTFont {
        CTFontCreateWithName((bold ? "HiraMinProN-W6" : "HiraMinProN-W3") as CFString, size, nil)
    }

    static func base(size: CGFloat, bold: Bool, style: CTParagraphStyle) -> [NSAttributedString.Key: Any] {
        [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size: size, bold: bold),
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style,
            NSAttributedString.Key(kCTVerticalFormsAttributeName as String): true,
            // 日本語として組む（行頭に 。」 などが来ないようにする）
            NSAttributedString.Key(kCTLanguageAttributeName as String): "ja",
            // 文字の色は描くときに決める（昼と夜で変えるため）
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
    }

    static func piece(_ run: TextRun, size: CGFloat, bold: Bool, style: CTParagraphStyle) -> NSAttributedString {
        let attrs = base(size: size, bold: bold, style: style)
        let rubyKey = NSAttributedString.Key(kCTRubyAnnotationAttributeName as String)
        if let r = run.ruby {
            var a = attrs
            a[rubyKey] = rubyAnnotation(r)
            return NSAttributedString(string: run.text, attributes: a)
        }
        if run.emphasis {
            // 傍点は、1文字ずつに「﹅」のルビを付けて出す
            let s = NSMutableAttributedString()
            for ch in run.text {
                var a = attrs
                if !ch.isWhitespace { a[rubyKey] = rubyAnnotation("﹅") }
                s.append(NSAttributedString(string: String(ch), attributes: a))
            }
            return s
        }
        return NSAttributedString(string: run.text, attributes: attrs)
    }

    static func rubyAnnotation(_ text: String, color: CGColor? = nil) -> CTRubyAnnotation {
        var attrs: [CFString: Any] = [kCTRubyAnnotationSizeFactorAttributeName: 0.5]
        if let color { attrs[kCTForegroundColorAttributeName] = color }
        return CTRubyAnnotationCreateWithAttributes(.auto, .auto, .before, text as CFString, attrs as CFDictionary)
    }

    /// 文字とルビに、じかに色をつける。
    /// 描く先の色にまかせると、ルビを描いたあとで黒に戻ってしまい、夜にそこから先が読めなくなる。
    static func colored(_ text: NSAttributedString, _ color: CGColor) -> NSAttributedString {
        let s = NSMutableAttributedString(attributedString: text)
        let all = NSRange(location: 0, length: s.length)
        let rubyKey = NSAttributedString.Key(kCTRubyAnnotationAttributeName as String)
        s.removeAttribute(NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String), range: all)
        s.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String), value: color, range: all)
        text.enumerateAttribute(rubyKey, in: all) { value, range, _ in
            guard let value, let ruby = CTRubyAnnotationGetTextForPosition(value as! CTRubyAnnotation, .before) else { return }
            s.addAttribute(rubyKey, value: rubyAnnotation(ruby as String, color: color), range: range)
        }
        return s
    }

    static func paragraphStyle(lineHeight: CGFloat, indent: CGFloat, bottom: Bool, raise: CGFloat) -> CTParagraphStyle {
        var lh = lineHeight
        var head = indent
        var tail = -raise
        var align: CTTextAlignment = bottom ? .right : .natural
        let f = MemoryLayout<CGFloat>.size
        return withUnsafeBytes(of: &lh) { lhp in
            withUnsafeBytes(of: &head) { hp in
                withUnsafeBytes(of: &tail) { tp in
                    withUnsafeBytes(of: &align) { ap in
                        let settings = [
                            CTParagraphStyleSetting(spec: .minimumLineHeight, valueSize: f, value: lhp.baseAddress!),
                            CTParagraphStyleSetting(spec: .maximumLineHeight, valueSize: f, value: lhp.baseAddress!),
                            CTParagraphStyleSetting(spec: .firstLineHeadIndent, valueSize: f, value: hp.baseAddress!),
                            CTParagraphStyleSetting(spec: .headIndent, valueSize: f, value: hp.baseAddress!),
                            CTParagraphStyleSetting(spec: .tailIndent, valueSize: f, value: tp.baseAddress!),
                            CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: ap.baseAddress!),
                        ]
                        return CTParagraphStyleCreate(settings, settings.count)
                    }
                }
            }
        }
    }
}
