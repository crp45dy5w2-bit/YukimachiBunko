import SwiftUI

/// ページ移動のパネル：スライダーとページ番号、その下に目次としおりの一覧。
struct JumpCard: View {
    @ObservedObject var reader: ReaderStore
    @Environment(\.night) private var night
    @State private var sliderValue: Double = 0
    @State private var pageText = ""
    @State private var tab: Tab = .contents
    @FocusState private var fieldFocused: Bool

    enum Tab: Hashable { case contents, bookmarks }

    var body: some View {
        let p = Palette(night: night)
        let count = max(reader.pageCount, 1)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("ページ移動")
                    .font(.custom("HiraMinProN-W6", size: 17))
                    .foregroundStyle(p.iconStrong)
                Spacer()
                Button {
                    reader.jumpVisible = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(p.icon)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("閉じる (esc)")
            }

            // ページ番号と、スライダー（縦書きの本なので、右がはじめ・左がおわり）
            HStack(spacing: 10) {
                TextField("", text: $pageText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(p.iconStrong)
                    .frame(width: 52, height: 30)
                    .padding(.horizontal, 6)
                    .background(p.selectedFill, in: RoundedRectangle(cornerRadius: 7))
                    .focused($fieldFocused)
                    .onSubmit { jumpToTypedPage() }
                Text("/ \(count) ページ")
                    .font(.system(size: 13))
                    .foregroundStyle(p.icon)
                Spacer()
                Text(percent(count))
                    .font(.system(size: 12, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(p.iconWeak)
            }

            HStack(spacing: 8) {
                Text("おわり").font(.system(size: 10)).foregroundStyle(p.iconWeak)
                Slider(value: $sliderValue, in: 0...Double(max(count - 1, 1)))
                    .environment(\.layoutDirection, .rightToLeft)
                    .onChange(of: sliderValue) {
                        let target = Int(sliderValue.rounded())
                        if target != reader.page { reader.goTo(page: target) }
                        if !fieldFocused { pageText = "\(reader.page + 1)" }
                    }
                Text("はじめ").font(.system(size: 10)).foregroundStyle(p.iconWeak)
            }

            Picker("", selection: $tab) {
                Text("目次").tag(Tab.contents)
                Text("しおり（\(reader.bookmarks.count)）").tag(Tab.bookmarks)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch tab {
            case .contents: contents(p)
            case .bookmarks: bookmarks(p)
            }
        }
        .padding(22)
        .frame(width: 480, height: 560)
        // 後ろの本文が透けないよう、パネルは不透明に
        .background(night ? Color(red: 0.13, green: 0.15, blue: 0.22) : Color.white,
                    in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.panelStroke))
        .shadow(color: .black.opacity(night ? 0.4 : 0.10), radius: 24, y: 8)
        .onAppear {
            sliderValue = Double(reader.page)
            pageText = "\(reader.page + 1)"
            // 目次がない本は、しおりのほうを先に見せる
            if (reader.layout?.headings.isEmpty ?? true) && !reader.bookmarks.isEmpty { tab = .bookmarks }
        }
        .onChange(of: reader.page) {
            if Int(sliderValue.rounded()) != reader.page { sliderValue = Double(reader.page) }
            if !fieldFocused { pageText = "\(reader.page + 1)" }
        }
    }

    private func percent(_ count: Int) -> String {
        guard count > 1 else { return "" }
        return "\(Int((Double(reader.page) / Double(count - 1) * 100).rounded()))%"
    }

    private func jumpToTypedPage() {
        let digits = pageText.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? pageText
        guard let n = Int(digits.trimmingCharacters(in: .whitespaces)) else {
            pageText = "\(reader.page + 1)"
            return
        }
        let target = min(max(n, 1), reader.pageCount) - 1
        reader.goTo(page: target)
        sliderValue = Double(target)
        pageText = "\(target + 1)"
    }

    // MARK: 目次

    @ViewBuilder
    private func contents(_ p: Palette) -> some View {
        let headings = reader.layout?.headings ?? []
        if headings.isEmpty {
            empty(p, "この本には見出しがありません。\nスライダーかページ番号で移動できます。")
        } else if let layout = reader.layout {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if layout.cover != nil {
                            row(title: "表紙", level: 1, page: 0, p: p)
                        }
                        ForEach(Array(headings.enumerated()), id: \.offset) { i, h in
                            row(title: h.title, level: h.level, page: layout.page(containing: h.location), p: p)
                                .id(i)
                        }
                    }
                }
                .onAppear {
                    // いま読んでいる章のあたりを見せる
                    if let i = headings.lastIndex(where: { layout.page(containing: $0.location) <= reader.page }) {
                        proxy.scrollTo(i, anchor: .center)
                    }
                }
            }
        }
    }

    private func row(title: String, level: Int, page: Int, p: Palette) -> some View {
        let current = currentChapterPage == page
        return JumpRow(selected: current, action: { reader.goTo(page: page); reader.jumpVisible = false }) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.custom(level <= 1 || current ? "HiraMinProN-W6" : "HiraMinProN-W3", size: level <= 1 ? 15 : 14))
                    .foregroundStyle(current ? p.iconStrong : p.icon)
                    .lineLimit(1)
                    .padding(.leading, CGFloat(max(level - 1, 0)) * 16)
                Spacer()
                Text("\(page + 1)")
                    .font(.system(size: 12, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(p.iconWeak)
            }
        }
    }

    /// いま読んでいるページが含まれる章の、はじめのページ
    private var currentChapterPage: Int? {
        guard let layout = reader.layout else { return nil }
        var pages = layout.headings.map { layout.page(containing: $0.location) }
        if layout.cover != nil { pages.insert(0, at: 0) }
        return pages.filter { $0 <= reader.page }.max()
    }

    // MARK: しおり

    @ViewBuilder
    private func bookmarks(_ p: Palette) -> some View {
        if reader.bookmarks.isEmpty {
            empty(p, "しおりはまだありません。\n読んでいるページで ⌘D か、右下のしおりのボタンで挟めます。")
        } else if let layout = reader.layout {
            let list = reader.bookmarks.sorted { $0.anchor < $1.anchor }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(list) { b in
                        let page = layout.page(containing: b.anchor)
                        JumpRow(selected: page == reader.page, action: { reader.goTo(page: page); reader.jumpVisible = false }) {
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(BookmarkRibbon.color(night: night))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(b.excerpt.isEmpty ? "（ページ \(page + 1)）" : b.excerpt)
                                        .font(.custom("HiraMinProN-W3", size: 14))
                                        .foregroundStyle(page == reader.page ? p.iconStrong : p.icon)
                                        .lineLimit(1)
                                    Text(b.created.formatted(date: .abbreviated, time: .shortened))
                                        .font(.system(size: 10))
                                        .foregroundStyle(p.iconWeak)
                                }
                                Spacer()
                                Text("\(page + 1)")
                                    .font(.system(size: 12, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(p.iconWeak)
                                Button {
                                    reader.removeBookmark(b)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(p.iconWeak)
                                        .frame(width: 22, height: 22)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help("このしおりを外す")
                            }
                        }
                    }
                }
            }
        }
    }

    private func empty(_ p: Palette, _ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(p.icon)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// 一覧の1行（触れると薄く色がつく）
struct JumpRow<Content: View>: View {
    var selected = false
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var hovering = false
    @Environment(\.night) private var night

    var body: some View {
        Button(action: action) {
            content()
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(hovering || selected ? Palette(night: night).selectedFill : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// 右下の丸いボタン
struct IconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        let p = Palette(night: night)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.icon)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(help)
        .padding(4)
        .background(p.panel, in: Circle())
        .overlay(Circle().stroke(p.panelStroke))
    }
}

/// しおりの紐。上から垂れて、先が燕尾に切れている。
struct BookmarkRibbon: View {
    @Environment(\.night) private var night

    static func color(night: Bool) -> Color {
        night ? Color(red: 0.82, green: 0.48, blue: 0.48) : Color(red: 0.70, green: 0.28, blue: 0.28)
    }

    var body: some View {
        RibbonShape()
            .fill(Self.color(night: night).opacity(night ? 0.85 : 0.8))
            .shadow(color: .black.opacity(night ? 0.3 : 0.12), radius: 1.5, x: 0.5, y: 1)
    }

    struct RibbonShape: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            let notch = r.width * 0.7
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY - notch))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}
