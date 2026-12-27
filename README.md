<p align="center">
  <img src="docs/icon.png" width="128" alt="Yukimachi Bunko のアイコン">
</p>

<h1 align="center">Yukimachi Bunko</h1>

<p align="center">ページをめくると、雪が降る。<br>雪の町で読む、青空文庫の縦書きビューア（macOS）</p>

---

## できること

- **青空文庫をさがして読める** — 題名や作家の名前（ひらがなでも）で、約1万8千の作品から探せます
- **縦書き・ルビつき** — 文庫本のように右から左へ。ルビ、傍点、見出し、字下げ、外字にも対応
- **めくると、雪が降る** — ページをめくるたびに雪がひらひら。紙をめくる「さらっ」という音も
- **文庫本の表紙** — 本を開くと、カバーを外した文庫本のような表紙から始まります
- **しおりと目次** — しおりを挟んだり、目次やページ番号ですぐに移動できます
- **雨・昼と夜** — 雨にすると雨音が流れ、夜にすると町の窓に灯りがともります
- **読んだところを覚えている** — 本ごとに続きから開きます

音も、町並みも、表紙も、すべてコードの中で作っています。

## ダウンロード

[Releases](../../releases/latest) から `YukimachiBunko.zip` をダウンロードしてください。macOS 14 以降（Apple シリコン / Intel）。

Apple の有料の署名を受けていないため、**はじめて開くときだけ** Mac が確認の画面を出します。
一度開こうとしたあと、**システム設定 → プライバシーとセキュリティ** のいちばん下にある **「このまま開く」** を押してください。
くわしい手順は配布ページ（`docs/index.html`、GitHub Pages で公開）にあります。

## 操作

| キー | すること |
| --- | --- |
| ← ／ スペース | 次のページ（本文の左側をクリック、トラックパッドで払う でも） |
| → ／ ⇧ スペース | 前のページ（本文の右側をクリック でも） |
| ⌘ F | 本を探す |
| ⌘ D | しおりを挟む／外す |
| ⌘ J | ページ移動・目次・しおりの一覧 |
| ⌘ ＋ ／ ⌘ − | 文字を大きく／小さく |
| ⌃ ⌘ F | 全画面にする／やめる |

## 青空文庫について

作品の一覧と本文は、[青空文庫](https://www.aozora.gr.jp/)のサイトからその都度ダウンロードしています（一覧は週に1回、本文は一度読んだら端末に保存）。
このアプリは青空文庫の公式アプリではありません。作品を利用するときは、青空文庫の[収録ファイルの取り扱い規準](https://www.aozora.gr.jp/guide/kijyunn.html)に従ってください。
すばらしい図書館を作り続けているボランティアの皆さんに感謝します。

## 自分でビルドする

1. Xcode（16 以降）で `YukimachiBunko.xcodeproj` を開く
2. ⌘R で実行

コマンドでビルドする場合:

```bash
xcodebuild -project YukimachiBunko.xcodeproj -scheme YukimachiBunko -configuration Release build
```

## フォルダの中身

| 場所 | 中身 |
| --- | --- |
| `YukimachiBunko/` | アプリのソースコード（SwiftUI） |
| `YukimachiBunko/Catalog.swift` | 青空文庫の作品一覧の読み込みと検索 |
| `YukimachiBunko/AozoraText.swift` | 青空文庫の記法（ルビ・注記・外字）の読み取り |
| `YukimachiBunko/Typesetter.swift` | 縦書きの組版とページ分け（Core Text） |
| `YukimachiBunko/CoverArt.swift` | 表紙を描く |
| `YukimachiBunko/Navigation.swift` | ページ移動・目次・しおり |
| `YukimachiBunko/PageSound.swift` | ページをめくる音の合成 |
| `docs/` | 配布ページ（GitHub Pages） |
| `Tools/make_icon.swift` | アイコンを描くスクリプト |
| `Tools/package_free.sh` | 配布用の zip を作るスクリプト |

姉妹アプリ：[Yukimachi](https://github.com/crp45dy5w2-bit/Yukimachi)（書く）、[Yukimachi Timer](https://github.com/crp45dy5w2-bit/YukimachiTimer)（はかる）、[Yukimachi Monitor](https://github.com/crp45dy5w2-bit/YukimachiMonitor)（見る）、[Yukimachi Chord](https://github.com/crp45dy5w2-bit/YukimachiChord)（弾く）、[Yukimachi Tantei](https://github.com/crp45dy5w2-bit/YukimachiTantei)（さがす）、[Yukimachi Kissa](https://github.com/crp45dy5w2-bit/YukimachiKissa)（話す）、[Yukimachi Kamenoko](https://github.com/crp45dy5w2-bit/YukimachiKamenoko)（眺める）、[Yukimachi Yozora](https://github.com/crp45dy5w2-bit/YukimachiYozora)（見上げる）、[Yukimachi micro.](https://github.com/crp45dy5w2-bit/YukimachiMicro)（のぞく）、[Yukimachi cosmos.](https://github.com/crp45dy5w2-bit/YukimachiCosmos)（見届ける）、[Yukimachi atom.](https://github.com/crp45dy5w2-bit/YukimachiAtom)（くっつける）、[Yukimachi quanta.](https://github.com/crp45dy5w2-bit/YukimachiQuanta)（そそぐ）、[Yukimachi Law](https://github.com/crp45dy5w2-bit/YukimachiLaw)（引く）、[Yukimachi Drive](https://github.com/crp45dy5w2-bit/YukimachiDrive)（歪ませる）

## ライセンス

[MIT License](LICENSE)（ソースコードについて。青空文庫の作品はそれぞれの規準に従います）

---

<p align="center"><sub>POWERED BY CLAUDE CODE</sub></p>
