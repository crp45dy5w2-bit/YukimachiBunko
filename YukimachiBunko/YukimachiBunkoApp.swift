import SwiftUI

enum FontSize {
    static let key = "fontSize"
    static let `default`: Double = 20
    static let range: ClosedRange<Double> = 12...40
    static let step: Double = 2

    static func bigger(_ s: Double) -> Double { min(range.upperBound, s + step) }
    static func smaller(_ s: Double) -> Double { max(range.lowerBound, s - step) }
}

extension Notification.Name {
    static let showSearch = Notification.Name("YukimachiBunkoShowSearch")
    static let turnPage = Notification.Name("YukimachiBunkoTurnPage")   // object: 1 = 次, -1 = 前
    static let toggleBookmark = Notification.Name("YukimachiBunkoToggleBookmark")
    static let showJump = Notification.Name("YukimachiBunkoShowJump")
}

/// しおり。本文の何文字目のページに挟んだかを覚えておく。
struct Bookmark: Codable, Identifiable, Hashable {
    var id = UUID()
    var anchor: Int        // そのページの最初の文字（表紙なら -1）
    var excerpt: String    // そのページの書き出し
    var created = Date()
}

@main
struct YukimachiBunkoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var reader = ReaderStore()
    @StateObject private var catalog = Catalog()
    @AppStorage(FontSize.key) private var fontSize = FontSize.default

    var body: some Scene {
        WindowGroup {
            ReaderScreen(reader: reader, catalog: catalog)
                .frame(minWidth: 800, minHeight: 520)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("本を探す…") { NotificationCenter.default.post(name: .showSearch, object: nil) }
                    .keyboardShortcut("f")
                Button("本を探す…") { NotificationCenter.default.post(name: .showSearch, object: nil) }
                    .keyboardShortcut("o")
            }
            CommandMenu("ページ") {
                Button("次のページ") { NotificationCenter.default.post(name: .turnPage, object: 1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("前のページ") { NotificationCenter.default.post(name: .turnPage, object: -1) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Divider()
                Button("しおりを挟む／外す") { NotificationCenter.default.post(name: .toggleBookmark, object: nil) }
                    .keyboardShortcut("d")
                Button("ページ移動・目次・しおり…") { NotificationCenter.default.post(name: .showJump, object: nil) }
                    .keyboardShortcut("j")
            }
            CommandGroup(after: .textFormatting) {
                Button("文字を大きく") { fontSize = FontSize.bigger(fontSize) }
                    .keyboardShortcut("+")
                Button("文字を小さく") { fontSize = FontSize.smaller(fontSize) }
                    .keyboardShortcut("-")
                Button("文字の大きさを元に戻す") { fontSize = FontSize.default }
                    .keyboardShortcut("0")
                Divider()
                Button("本文の範囲を元に戻す") {
                    NotificationCenter.default.post(name: TextArea.resetNotification, object: nil)
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

// MARK: - 読んでいる本

/// 開いている本と、いまのページ。どこまで読んだかは本ごとに覚えておく。
@MainActor
final class ReaderStore: ObservableObject {
    @Published private(set) var work: Work?
    @Published private(set) var layout: BookLayout?
    @Published private(set) var page = 0
    @Published private(set) var status: String?
    @Published private(set) var recents: [Work] = []
    @Published var searchVisible = false
    @Published var jumpVisible = false
    /// 開いている本のしおり（挟んだ順）
    @Published private(set) var bookmarks: [Bookmark] = []

    private var book: Book?
    /// いまのページの最初の文字。組み直しても同じところを開くための目印。
    private var anchor = 0
    private var layoutToken = 0
    private var pendingLayout: DispatchWorkItem?
    private var lastLayoutKey: String?

    private let recentsKey = "recents"
    private let positionsKey = "positions"
    private let bookmarksKey = "bookmarks"

    init() {
        if let data = UserDefaults.standard.data(forKey: recentsKey),
           let list = try? JSONDecoder().decode([Work].self, from: data) {
            recents = list
        }
        if let last = recents.first {
            open(last)
        } else {
            searchVisible = true
        }
    }

    var pageCount: Int { layout?.pages.count ?? 0 }

    func open(_ w: Work) {
        work = w
        book = nil
        layout = nil
        lastLayoutKey = nil
        status = "「\(w.title)」を読み込んでいます…"
        searchVisible = false
        jumpVisible = false
        remember(w)
        bookmarks = loadBookmarks(for: w.id)
        anchor = (UserDefaults.standard.dictionary(forKey: positionsKey)?[w.id] as? Int) ?? BookLayout.coverAnchor   // はじめての本は表紙から
        Task {
            do {
                let b = try await AozoraLoader.load(w)
                guard work?.id == w.id else { return }
                book = b
                status = nil
                lastLayoutKey = nil
                if let size = pendingSize { layoutNow(size: size.0, fontSize: size.1) }
            } catch {
                guard work?.id == w.id else { return }
                status = "読み込めませんでした。インターネットにつながっているか確かめてください。"
            }
        }
    }

    private var pendingSize: (CGSize, CGFloat)?

    /// 本文の範囲や文字の大きさが変わったら組み直す（変わっている途中は少し待つ）
    func requestLayout(size: CGSize, fontSize: CGFloat) {
        pendingSize = (size, fontSize)
        pendingLayout?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.layoutNow(size: size, fontSize: fontSize) }
        pendingLayout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + (layout == nil ? 0 : 0.18), execute: item)
    }

    private func layoutNow(size: CGSize, fontSize: CGFloat) {
        guard let book, size.width > 40, size.height > 40 else { return }
        let key = "\(work?.id ?? "")-\(Int(size.width))x\(Int(size.height))-\(fontSize)"
        guard key != lastLayoutKey else { return }
        lastLayoutKey = key
        layoutToken += 1
        let token = layoutToken
        if layout == nil { status = "組んでいます…" }
        Task.detached(priority: .userInitiated) {
            let l = Typesetter.layout(book, fontSize: fontSize, size: size)
            await MainActor.run {
                guard token == self.layoutToken else { return }
                self.layout = l
                self.page = l.page(containing: self.anchor)
                self.status = nil
            }
        }
    }

    /// ページをめくる。めくれたら true。
    @discardableResult
    func turn(_ delta: Int) -> Bool {
        guard let layout else { return false }
        let next = page + delta
        guard layout.pages.indices.contains(next) else { return false }
        page = next
        anchor = layout.anchor(of: next)
        savePosition()
        return true
    }

    func goTo(page p: Int) {
        guard let layout, layout.pages.indices.contains(p) else { return }
        page = p
        anchor = layout.anchor(of: p)
        savePosition()
    }

    // MARK: しおり

    /// いまのページにしおりが挟まっているか
    var currentPageBookmarked: Bool {
        guard let layout else { return false }
        return bookmarks.contains { layout.page(containing: $0.anchor) == page }
    }

    /// いまのページにしおりを挟む。もう挟まっていれば外す。
    func toggleBookmark() {
        guard let layout, let work else { return }
        if currentPageBookmarked {
            bookmarks.removeAll { layout.page(containing: $0.anchor) == page }
        } else {
            bookmarks.append(Bookmark(anchor: layout.anchor(of: page), excerpt: layout.excerpt(of: page)))
        }
        saveBookmarks(for: work.id)
    }

    func removeBookmark(_ b: Bookmark) {
        guard let work else { return }
        bookmarks.removeAll { $0.id == b.id }
        saveBookmarks(for: work.id)
    }

    /// 本文の何文字目かを指定して、そのページを開く
    func goTo(anchor a: Int) {
        guard let layout else { return }
        goTo(page: layout.page(containing: a))
    }

    private func loadBookmarks(for id: String) -> [Bookmark] {
        guard let all = UserDefaults.standard.dictionary(forKey: bookmarksKey),
              let data = all[id] as? Data,
              let list = try? JSONDecoder().decode([Bookmark].self, from: data) else { return [] }
        return list
    }

    private func saveBookmarks(for id: String) {
        var all = UserDefaults.standard.dictionary(forKey: bookmarksKey) ?? [:]
        all[id] = try? JSONEncoder().encode(bookmarks)
        UserDefaults.standard.set(all, forKey: bookmarksKey)
    }

    private func savePosition() {
        guard let work else { return }
        var d = UserDefaults.standard.dictionary(forKey: positionsKey) ?? [:]
        d[work.id] = anchor
        UserDefaults.standard.set(d, forKey: positionsKey)
    }

    private func remember(_ w: Work) {
        recents.removeAll { $0.id == w.id }
        recents.insert(w, at: 0)
        if recents.count > 30 { recents.removeLast(recents.count - 30) }
        if let data = try? JSONEncoder().encode(recents) {
            UserDefaults.standard.set(data, forKey: recentsKey)
        }
    }

    func forget(_ w: Work) {
        recents.removeAll { $0.id == w.id }
        if let data = try? JSONEncoder().encode(recents) {
            UserDefaults.standard.set(data, forKey: recentsKey)
        }
    }
}

// MARK: - 画面

/// 画面全体：白い背景、下に町並み、中央に縦書きの本文、その上に雪、右下にボタン。
struct ReaderScreen: View {
    @ObservedObject var reader: ReaderStore
    @ObservedObject var catalog: Catalog
    @AppStorage(FontSize.key) private var fontSize = FontSize.default
    @StateObject private var area = TextArea()
    @State private var dragOrigin: TextArea.Edges?
    @State private var adjusting = false
    @AppStorage("weather") private var weather: Weather = .snow
    @AppStorage("autoFall") private var autoFall = false
    @AppStorage(PageSound.mutedKey) private var muted = false
    @AppStorage("night") private var night = false
    @State private var keyMonitor: Any?
    private let snow = SnowField()

    private func updateAmbience() {
        Ambience.shared.update(rain: weather == .rain, muted: muted)
    }

    private func turn(_ delta: Int) {
        guard !reader.searchVisible, !reader.jumpVisible else { return }
        if reader.turn(delta) {
            snow.pageBurst()
            PageSound.shared.play()
        }
    }

    private func cornerDrag(_ corner: UnitPoint, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { v in
                if dragOrigin == nil { dragOrigin = area.edges }
                adjusting = true
                area.move(corner, from: dragOrigin!, by: v.translation, in: size)
            }
            .onEnded { _ in
                dragOrigin = nil
                adjusting = false
            }
    }

    var body: some View {
        let p = Palette(night: night)
        ZStack(alignment: .bottomTrailing) {
            Color.white
            LinearGradient(colors: [Palette.nightSkyTop, Palette.nightSkyBottom],
                           startPoint: .top, endPoint: .bottom)
                .opacity(night ? 1 : 0)

            CityscapeView(night: false)
                .opacity(night ? 0 : 1)
            CityscapeView(night: true)
                .opacity(night ? 1 : 0)

            // 本文
            GeometryReader { geo in
                let rect = area.rect(in: geo.size)
                ZStack {
                    if let layout = reader.layout {
                        PageView(layout: layout, page: reader.page, color: p.textColor.cgColor, night: night,
                                 onTurn: { turn($0) })
                            .id(reader.page)
                            .transition(.opacity)
                    }
                    if let status = reader.status {
                        Text(status)
                            .font(.custom("HiraMinProN-W3", size: 14))
                            .foregroundStyle(p.icon)
                    } else if reader.work == nil {
                        Button("青空文庫から本を探す") { reader.searchVisible = true }
                            .buttonStyle(.plain)
                            .font(.custom("HiraMinProN-W3", size: 15))
                            .foregroundStyle(p.icon)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .onAppear { reader.requestLayout(size: rect.size, fontSize: CGFloat(fontSize)) }
                .onChange(of: rect.size) { reader.requestLayout(size: rect.size, fontSize: CGFloat(fontSize)) }
                .onChange(of: fontSize) { reader.requestLayout(size: rect.size, fontSize: CGFloat(fontSize)) }
                .onChange(of: reader.work?.id) { reader.requestLayout(size: rect.size, fontSize: CGFloat(fontSize)) }

                // 本文の下に、題名とページ
                if let work = reader.work, reader.layout != nil {
                    Text("\(work.title)　\(work.author)　　\(reader.page + 1) / \(reader.pageCount)")
                        .font(.custom("HiraMinProN-W3", size: 11))
                        .foregroundStyle(p.iconWeak)
                        .lineLimit(1)
                        .position(x: rect.midX, y: rect.maxY + 22)
                        .allowsHitTesting(false)
                }

                // しおりが挟まっているページには、本文の右上に紐が垂れる
                if reader.currentPageBookmarked {
                    BookmarkRibbon()
                        .frame(width: 11, height: 84)
                        .position(x: rect.maxX + 14, y: rect.minY + 30)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                if adjusting {
                    Rectangle()
                        .strokeBorder(p.outline, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .allowsHitTesting(false)
                }
            }

            SnowView(field: snow, weather: weather, autoFall: autoFall, night: night)
                .allowsHitTesting(false)

            // 左上の「 と 右下の 」
            GeometryReader { geo in
                let rect = area.rect(in: geo.size)
                CornerHandle(glyph: "「", help: "ドラッグして本文の範囲を変える")
                    .position(x: rect.minX - 16, y: rect.minY - 10)
                    .gesture(cornerDrag(.topLeading, size: geo.size))
                CornerHandle(glyph: "」", help: "ドラッグして本文の範囲を変える")
                    .position(x: rect.maxX + 16, y: rect.maxY + 10)
                    .gesture(cornerDrag(.bottomTrailing, size: geo.size))
            }

            HStack(spacing: 14) {
                SearchButton { reader.searchVisible = true }
                if reader.layout != nil {
                    HStack(spacing: 6) {
                        IconButton(symbol: "list.bullet", help: "ページ移動・目次・しおり (⌘J)") { reader.jumpVisible = true }
                        IconButton(symbol: reader.currentPageBookmarked ? "bookmark.fill" : "bookmark",
                                   help: reader.currentPageBookmarked ? "しおりを外す (⌘D)" : "しおりを挟む (⌘D)") {
                            reader.toggleBookmark()
                        }
                    }
                }
                WeatherControls(weather: $weather, autoFall: $autoFall)
                DayNightToggle(night: $night)
                SoundToggle()
                FontSizeControls(size: $fontSize)
            }
            .padding(28)

            if reader.searchVisible {
                Color.black.opacity(night ? 0.25 : 0.06)
                    .onTapGesture { if reader.work != nil { reader.searchVisible = false } }
                    .transition(.opacity)
                SearchCard(reader: reader, catalog: catalog)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }

            if reader.jumpVisible {
                Color.black.opacity(night ? 0.25 : 0.06)
                    .onTapGesture { reader.jumpVisible = false }
                    .transition(.opacity)
                JumpCard(reader: reader)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .environment(\.night, night)
        .animation(.easeInOut(duration: 1.2), value: night)
        .animation(.easeInOut(duration: 0.22), value: reader.page)
        .animation(.easeOut(duration: 0.18), value: reader.searchVisible)
        .animation(.easeOut(duration: 0.18), value: reader.jumpVisible)
        .animation(.easeOut(duration: 0.25), value: reader.currentPageBookmarked)
        .ignoresSafeArea()
        .onAppear {
            updateAmbience()
            installKeys()
        }
        .onChange(of: weather) { updateAmbience() }
        .onChange(of: muted) { updateAmbience() }
        .onReceive(NotificationCenter.default.publisher(for: .showSearch)) { _ in
            reader.jumpVisible = false
            reader.searchVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .showJump)) { _ in
            if reader.layout != nil && !reader.searchVisible { reader.jumpVisible = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleBookmark)) { _ in
            if !reader.searchVisible { reader.toggleBookmark() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .turnPage)) { n in
            turn((n.object as? Int) ?? 1)
        }
        .background(WindowSetup())
    }

    /// 矢印キーとスペースでページをめくる（縦書きなので ← が次のページ）
    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if reader.searchVisible || reader.jumpVisible { return e }
            let mods = e.modifierFlags.intersection([.command, .option, .control])
            guard mods.isEmpty else { return e }
            switch e.keyCode {
            case 49:                    // スペース（shift で戻る）
                turn(e.modifierFlags.contains(.shift) ? -1 : 1); return nil
            case 125, 121:              // ↓ / page down
                turn(1); return nil
            case 126, 116:              // ↑ / page up
                turn(-1); return nil
            case 115:                   // home
                reader.goTo(page: 0); return nil
            case 119:                   // end
                reader.goTo(page: reader.pageCount - 1); return nil
            default:
                return e
            }
        }
    }
}

/// 1ページを描く。左側を押すと次のページ、右側を押すと前のページ。
struct PageView: NSViewRepresentable {
    let layout: BookLayout
    let page: Int
    let color: CGColor
    let night: Bool
    let onTurn: (Int) -> Void

    func makeNSView(context: Context) -> PageNSView { PageNSView() }

    func updateNSView(_ v: PageNSView, context: Context) {
        v.layout = layout
        v.page = page
        v.color = color
        v.night = night
        v.onTurn = onTurn
        v.needsDisplay = true
    }

    final class PageNSView: NSView {
        var layout: BookLayout?
        var page = 0
        var color = CGColor(gray: 0.18, alpha: 1)
        var night = false
        var onTurn: ((Int) -> Void)?
        private var scrollSum: CGFloat = 0
        private var scrollLocked = false

        override var isOpaque: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            guard let layout, let ctx = NSGraphicsContext.current?.cgContext else { return }
            // 縦書きは右上から始まるので、右上にそろえて描く
            let r = CGRect(x: bounds.maxX - layout.size.width, y: bounds.maxY - layout.size.height,
                           width: layout.size.width, height: layout.size.height)
            layout.draw(page: page, in: ctx, rect: r, color: color, night: night)
        }

        override func mouseUp(with event: NSEvent) {
            let p = convert(event.locationInWindow, from: nil)
            onTurn?(p.x < bounds.midX ? 1 : -1)
        }

        /// トラックパッドで横に払う／ホイールを回す でもめくれる
        override func scrollWheel(with event: NSEvent) {
            if event.phase == .began || (event.phase.isEmpty && event.momentumPhase.isEmpty && !scrollLocked) {
                if event.phase == .began { scrollSum = 0; scrollLocked = false }
            }
            if event.phase == .ended || event.phase == .cancelled {
                scrollSum = 0; scrollLocked = false; return
            }
            guard event.momentumPhase.isEmpty, !scrollLocked else { return }
            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            // 右に払う（指を右へ）→ 次のページ。下に回す → 次のページ。
            scrollSum += abs(dx) > abs(dy) ? dx : -dy
            let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 60 : 3
            if abs(scrollSum) > threshold {
                onTurn?(scrollSum > 0 ? 1 : -1)
                scrollSum = 0
                // トラックパッドは1回払うと1ページだけ
                if event.hasPreciseScrollingDeltas { scrollLocked = true }
            }
        }
    }
}

// MARK: - 本を探す

struct SearchCard: View {
    @ObservedObject var reader: ReaderStore
    @ObservedObject var catalog: Catalog
    @State private var query = ""
    @FocusState private var focused: Bool
    @Environment(\.night) private var night

    private var results: [Work] { catalog.search(query) }

    var body: some View {
        let p = Palette(night: night)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("青空文庫をさがす")
                    .font(.custom("HiraMinProN-W6", size: 17))
                    .foregroundStyle(p.iconStrong)
                Spacer()
                if reader.work != nil {
                    Button {
                        reader.searchVisible = false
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
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(p.iconWeak)
                TextField("題名や作家の名前（ひらがなでも）", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(p.iconStrong)
                    .focused($focused)
                    .onSubmit { if let first = results.first { reader.open(first) } }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(p.selectedFill, in: RoundedRectangle(cornerRadius: 9))

            content(p)
        }
        .padding(22)
        .frame(width: 520, height: 560)
        // 後ろの本文が透けないよう、パネルは不透明に
        .background(night ? Color(red: 0.13, green: 0.15, blue: 0.22) : Color.white,
                    in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.panelStroke))
        .shadow(color: .black.opacity(night ? 0.4 : 0.10), radius: 24, y: 8)
        .onAppear {
            catalog.loadIfNeeded()
            DispatchQueue.main.async { focused = true }
        }
    }

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            if reader.recents.isEmpty {
                hint(p, catalogNote ?? "読みたい本の題名か、作家の名前を入れてください。\n例：「檸檬」「宮沢賢治」「なつめ」")
            } else {
                Text("最近読んだ本")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(p.iconWeak)
                list(reader.recents, p, removable: true)
            }
        } else if case .ready = catalog.state {
            let r = results
            if r.isEmpty {
                hint(p, "見つかりませんでした。")
            } else {
                Text(r.count >= 300 ? "300件以上（もっと言葉を足すと絞れます）" : "\(r.count)件")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(p.iconWeak)
                list(r, p, removable: false)
            }
        } else {
            hint(p, catalogNote ?? "")
        }
    }

    private var catalogNote: String? {
        switch catalog.state {
        case .loading(let s): return s
        case .failed(let s): return s
        default: return nil
        }
    }

    private func hint(_ p: Palette, _ text: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(p.icon)
                .multilineTextAlignment(.center)
            if case .failed = catalog.state {
                Button("もう一度") { catalog.reload() }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func list(_ works: [Work], _ p: Palette, removable: Bool) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(works) { w in
                    WorkRow(work: w, current: w.id == reader.work?.id) { reader.open(w) }
                        .contextMenu {
                            if removable { Button("一覧から消す") { reader.forget(w) } }
                        }
                }
            }
        }
        .scrollIndicators(.automatic)
    }
}

struct WorkRow: View {
    let work: Work
    let current: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.night) private var night

    var body: some View {
        let p = Palette(night: night)
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(work.title + (work.subtitle.isEmpty ? "" : "　" + work.subtitle))
                        .font(.custom("HiraMinProN-W3", size: 15))
                        .foregroundStyle(p.iconStrong)
                        .lineLimit(1)
                    Text(work.author)
                        .font(.system(size: 12))
                        .foregroundStyle(p.icon)
                }
                Spacer()
                Text(work.kana)
                    .font(.system(size: 10))
                    .foregroundStyle(p.iconWeak)
                if current {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(p.icon)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(hovering ? p.selectedFill : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - 本文の範囲

/// 本文を置く範囲。画面の大きさに対する割合（0〜1）で覚えておく。
final class TextArea: ObservableObject {
    struct Edges: Equatable {
        var left: Double, top: Double, right: Double, bottom: Double
    }

    static let defaultEdges = Edges(left: 0.10, top: 0.08, right: 0.90, bottom: 0.74)
    static let resetNotification = Notification.Name("YukimachiBunkoResetTextArea")
    private static let key = "readArea"

    private let minWidth: CGFloat = 260
    private let minHeight: CGFloat = 200

    @Published var edges: Edges {
        didSet {
            UserDefaults.standard.set([edges.left, edges.top, edges.right, edges.bottom], forKey: Self.key)
        }
    }

    init() {
        if let a = UserDefaults.standard.array(forKey: Self.key) as? [Double], a.count == 4 {
            edges = Edges(left: a[0], top: a[1], right: a[2], bottom: a[3])
        } else {
            edges = Self.defaultEdges
        }
        NotificationCenter.default.addObserver(forName: Self.resetNotification, object: nil, queue: .main) { [weak self] _ in
            self?.edges = Self.defaultEdges
        }
    }

    func rect(in size: CGSize) -> CGRect {
        CGRect(x: (edges.left * size.width).rounded(), y: (edges.top * size.height).rounded(),
               width: ((edges.right - edges.left) * size.width).rounded(),
               height: ((edges.bottom - edges.top) * size.height).rounded())
    }

    func move(_ corner: UnitPoint, from start: Edges, by d: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let dx = d.width / size.width, dy = d.height / size.height
        let minW = minWidth / size.width, minH = minHeight / size.height
        let margin = 0.015
        var e = start
        if corner == .topLeading {
            e.left = min(max(start.left + dx, margin), start.right - minW)
            e.top = min(max(start.top + dy, margin), start.bottom - minH)
        } else {
            e.right = max(min(start.right + dx, 1 - margin), start.left + minW)
            e.bottom = max(min(start.bottom + dy, 1 - margin), start.top + minH)
        }
        edges = e
    }
}

// MARK: - 部品（Yukimachi と同じ見た目）

struct CornerHandle: View {
    let glyph: String
    let help: String
    @State private var hovering = false
    @Environment(\.night) private var night

    var body: some View {
        Text(glyph)
            .font(.custom("HiraMinProN-W3", size: 26))
            .foregroundStyle(hovering ? Palette(night: night).handleHover : Palette(night: night).handle)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.openHand.push() } else { NSCursor.pop() }
            }
            .help(help)
            .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

/// 右下の本のボタン（本を探す）
struct SearchButton: View {
    let action: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        let p = Palette(night: night)
        Button(action: action) {
            Image(systemName: "books.vertical")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.icon)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help("本を探す (⌘F)")
        .padding(4)
        .background(p.panel, in: Circle())
        .overlay(Circle().stroke(p.panelStroke))
    }
}

struct WeatherControls: View {
    @Binding var weather: Weather
    @Binding var autoFall: Bool
    @Environment(\.night) private var night
    private var p: Palette { Palette(night: night) }

    var body: some View {
        HStack(spacing: 2) {
            choice(.snow, symbol: "snowflake", help: "雪にする")
            choice(.rain, symbol: "cloud.rain", help: "雨にする")

            Rectangle()
                .fill(p.divider)
                .frame(width: 1, height: 16)
                .padding(.horizontal, 4)

            Button {
                autoFall.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: autoFall ? "play.fill" : "play")
                        .font(.system(size: 10, weight: .semibold))
                    Text("自動")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(autoFall ? p.iconStrong : p.icon)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(autoFall ? p.selectedFill : .clear, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(autoFall ? "自動で降らせるのをやめる" : "めくらなくても自動で降らせる")
        }
        .padding(4)
        .background(p.panel, in: Capsule())
        .overlay(Capsule().stroke(p.panelStroke))
        .animation(.easeOut(duration: 0.15), value: weather)
        .animation(.easeOut(duration: 0.15), value: autoFall)
    }

    private func choice(_ w: Weather, symbol: String, help: String) -> some View {
        let selected = weather == w
        return Button {
            weather = w
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? p.iconStrong : p.iconWeak)
                .frame(width: 30, height: 28)
                .background(selected ? p.selectedFill : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(help)
    }
}

struct SoundToggle: View {
    @AppStorage(PageSound.mutedKey) private var muted = false
    @Environment(\.night) private var night
    private var p: Palette { Palette(night: night) }

    var body: some View {
        Button {
            muted.toggle()
        } label: {
            Image(systemName: muted ? "speaker.slash" : "speaker.wave.2")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(muted ? p.iconWeak : p.icon)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(muted ? "音を出す" : "音を消す")
        .padding(4)
        .background(p.panel, in: Circle())
        .overlay(Circle().stroke(p.panelStroke))
    }
}

struct FontSizeControls: View {
    @Binding var size: Double
    @Environment(\.night) private var night
    private var p: Palette { Palette(night: night) }

    var body: some View {
        HStack(spacing: 4) {
            button("minus", help: "文字を小さく (⌘−)") { size = FontSize.smaller(size) }
                .disabled(size <= FontSize.range.lowerBound)
            Text("\(Int(size))")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(p.icon)
                .monospacedDigit()
                .frame(width: 24)
            button("plus", help: "文字を大きく (⌘＋)") { size = FontSize.bigger(size) }
                .disabled(size >= FontSize.range.upperBound)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(p.panel, in: Capsule())
        .overlay(Capsule().stroke(p.panelStroke))
    }

    private func button(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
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
    }
}

struct DayNightToggle: View {
    @Binding var night: Bool
    private var p: Palette { Palette(night: night) }

    var body: some View {
        Button {
            night.toggle()
        } label: {
            Image(systemName: night ? "moon.stars" : "sun.max")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.icon)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(night ? "昼にする" : "夜にする")
        .padding(4)
        .background(p.panel, in: Circle())
        .overlay(Circle().stroke(p.panelStroke))
    }
}

struct WindowSetup: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { WindowHook() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class WindowHook: NSView {
        private var done = false
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, !done else { return }
            done = true
            window.backgroundColor = .white
            window.titlebarAppearsTransparent = true
            window.collectionBehavior.insert(.fullScreenPrimary)
        }
    }
}
