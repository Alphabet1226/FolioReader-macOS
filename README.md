<p align="center">
  <img src="docs/icon.png" width="96" height="96" alt="Folio Reader macOS Icon" />
</p>

<h1 align="center">Folio Reader for macOS (Folio 阅笺)</h1>

<p align="center">
  <strong>A calm, native Swift/SwiftUI RSS &amp; Inoreader desktop client for macOS — engineered for radical noise reduction.</strong><br/>
  面向 macOS 的原生极简杂志风 RSS &amp; Inoreader 阅读器，以「长按大爆炸分词过滤」为核心，彻底降低信息流噪音。
</p>

<p align="center">
  <a href="https://github.com/Alphabet1226/FolioReader-macOS/releases"><img src="https://img.shields.io/github/v/release/Alphabet1226/FolioReader-macOS?style=flat-square&color=B8502C" alt="Release"></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2013%2B-181715?style=flat-square" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-Native%20SwiftUI%20%2B%20WidgetKit-E07A54?style=flat-square" alt="SwiftUI">
  <img src="https://img.shields.io/badge/License-MIT-3A9A65?style=flat-square" alt="MIT License">
</p>

---

## Why Folio Reader for macOS?

Inoreader does not offer a standalone native macOS desktop application. **Folio Reader** brings a zero-bloat, local-first native macOS experience (written purely in Swift, SwiftUI, AppKit, SQLite3 WAL, and WidgetKit with **zero third-party dependencies**) to Mac users — pairing typographic serenity with an unusually fast, tactile way to eliminate feed noise.

### Core Differentiator: Radical Noise Reduction ("Big Bang" Filtering)

Curated RSS feeds still suffer from sponsored roundups, affiliate promo alerts, repetitive digest announcements, and clickbait templates. Writing regex rules manually in a settings screen creates too much friction — so noise piles up.

Folio Reader solves this directly inside the reading flow:

1. **Long-Press "Big Bang" Word-Segmentation Filtering (长按大爆炸分词拦截)**
   - **Long-press (`0.35s`) or right-click** any article headline or body paragraph to burst the sentence into tappable word chips powered by Apple's `CFStringTokenizer` (supporting both English/Latin and CJK tokenization).
   - Tap a noisy word chip (e.g., `Sponsored`, `Black Friday`, `优惠券`), choose **Title / Body / Title + Body**, scope it to **This Feed Only** or **Global**, inspect the **live matched-article count** before confirming, and archive the noise in one click — with an instant **Undo** toast.
2. **Long-Press Image Blocking (重复广告图屏蔽)**
   - Long-press or right-click any repetitive promo banner or cover image to suppress matching URLs per-feed or globally across the home stream.
3. **Filter Studio & Regret Archive (拦截工坊与放行回收站)**
   - Blocked articles are never silently lost. Filter Studio lists every muted item with the exact rule badge and matched snippet, lets you toggle rules on/off, check hit counters, or click **Whitelist (`放行此文`)** if a rule caught something valuable.

---

## Inoreader Access Status

Folio Reader syncs with Inoreader exclusively through **OAuth 2.0** (loopback redirect `http://localhost:19482/callback`, scopes `read write`, automatic `refresh_token` renewal). Inoreader account passwords are never requested or stored.

- **Pro / Team accounts — available now.** Create an application in Inoreader under **Preferences → Developer API → New application**, then paste its **App ID** and **App Key** into Folio Reader's *Settings → Inoreader* and click **Authorize with Inoreader** (labeled `通过 Inoreader 授权` in the Chinese UI).
- **Free accounts — requested.** Inoreader currently limits API access to Pro / Team plans. Folio Reader has applied to Inoreader for a public OAuth application under their developer-portal exception for platforms Inoreader does not cover (macOS), so that Free-plan accounts can sign in too — with Free-plan limits enforced in the app and an "Upgrade to Inoreader Pro" link for Pro features.
- **Add your +1:** [Inoreader sync for Free accounts on macOS](https://github.com/Alphabet1226/FolioReader-macOS/discussions/1) — replies to this thread are shared with the Inoreader team as evidence of demand.

---

## Screenshots

### 1. Editorial 3-Column Sanctuary (Warm Paper Theme)
Clean 3-column layout with folder hierarchy, compact stream triage, Readability-style full-text extraction, and distraction-free magazine typography.

![Editorial 3-Column Reader](docs/screenshots/01-editorial-reader.png)

### 2. Long-Press "Big Bang" Word-Segmentation Keyword Filtering
Long-pressing a headline or paragraph splits it into interactive word chips (`CFStringTokenizer`) with single-feed vs. global scoping and live impact preview.

![Long-Press Big Bang Word-Segmentation Filtering](docs/screenshots/02-bigbang-filter.png)

### 3. Filter Studio — Muted Articles Archive & Rule Engine
Every filtered item remains auditable with its matched rule reason, snippet preview, and one-click whitelist recovery.

![Filter Studio and Muted Archive](docs/screenshots/03-filter-studio.png)

### 4. Reading Insights & 52-Week Heatmap
Tracks active reading time (automatically excluding idle/background windows), CJK-aware word count, streaks, and top feeds.

![Reading Insights and 52-Week Heatmap](docs/screenshots/04-reading-heatmap.png)

---

## Key Features

- **Inoreader Sync (OAuth 2.0)**: Signs in through Inoreader's OAuth 2.0 consent page (`http://localhost:19482/callback`) with automatic `refresh_token` renewal, pulls folders, subscriptions, and article streams (configurable `50 / 100 / 250 / 500` sync limits and continuation paging), and writes read/starred states back via REST API v0 (`https://www.inoreader.com/reader/api/0/...`).
- **4 Synchronized Paper Themes + System Appearance**: *Warm Paper*, *Pure Alabaster*, *Sepia Dusk*, and *Obsidian OLED*, plus `Follow System Theme`.
- **Keyboard-First macOS Triage**: `J` / `K` or `←` / `→` to navigate, `M` to toggle read, `S` to star, `F` to extract/restore full text, `⌘R` to sync, `⌘⌥1` for Filter Studio, `⌘⌥2` for Reading Insights.
- **Readability Full-Text & Video Support**: Per-feed automatic full-text extraction with duplicate-title stripping, plus native `AVKit` / `WKWebView` video & RSS enclosure playback.
- **Native macOS WidgetKit Extension**: Desktop widgets for *Today's Briefing* and *Reading Heatmap & Word Stats*.
- **Open Standards & Zero Lock-In**: Standard OPML 2.0 import/export, JSON snapshot backup, and optional WebDAV sync (`folio-sync-v1.json`).

---

## Download & Installation

1. Download the latest `Folio-macOS-v*.zip` from [GitHub Releases](https://github.com/Alphabet1226/FolioReader-macOS/releases).
2. Unzip and drag `Folio.app` into `/Applications`.
3. *(If macOS Gatekeeper prompts on first launch for an ad-hoc signed open-source build, right-click `Folio.app` -> **Open**, or run `xattr -cr /Applications/Folio.app`.)*

---

## Build from Source

Requires **macOS 13.0+** (macOS 14+ SDK for WidgetKit extension) and **Xcode / Swift 5.9+**:

```bash
git clone https://github.com/Alphabet1226/FolioReader-macOS.git
cd FolioReader-macOS
bash Scripts/build_macos_app.sh
# Output bundle: dist/Folio.app (including FolioWidget.appex)
```

Optional custom code-signing identity:

```bash
FOLIO_SIGN_IDENTITY="Developer ID Application: Your Name" bash Scripts/build_macos_app.sh
```

---

## Privacy & Security

- **No hardcoded API keys, secrets, or telemetry.** All OAuth credentials, tokens, feeds, and filter rules are stored strictly locally in `~/Library/Application Support/FolioReader/folio.sqlite`. Inoreader account passwords are never requested or stored.
- Network requests are made solely to the RSS/Atom/JSON feed URLs you subscribe to, Inoreader (`https://www.inoreader.com`) when enabled, or your own WebDAV endpoint if configured.

---

## License

MIT License — see [LICENSE](LICENSE).
