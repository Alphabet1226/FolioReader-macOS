# Changelog

All notable changes to **Folio Reader for macOS** (`Folio 阅笺`) are documented in this file.

## [Unreleased]

### Changed
- **OAuth 2.0-only Inoreader sign-in**: Removed the legacy ClientLogin (email/password) mode from the Inoreader settings page and sync code. Inoreader sync now uses OAuth 2.0 web authorization (loopback redirect `http://localhost:19482/callback`) with automatic `refresh_token` renewal, or a manually supplied access token. Legacy `client_login` configs fall back to OAuth 2.0 and stored passwords are dropped on load.
- **README**: Added an [Inoreader Access Status](README.md#inoreader-access-status) section (Pro/Team available now; Free-plan access requested from Inoreader) plus the public [+1 discussion](https://github.com/Alphabet1226/FolioReader-macOS/discussions/1); removed the stale Inoreader settings screenshot.

### Removed
- ClientLogin authentication (`/accounts/ClientLogin`), account email/password fields, and the stored `client_login` token from `InoreaderConfig`.

## [1.2.0] - 2026-12-16

### Added & Improved
- **Video & Media Playback**: Added `<video>`, RSS enclosure (`<enclosure>`, `<media:content>`, JSON Feed `attachments`), and embedded `<iframe>` (YouTube, Bilibili, Vimeo) playback via `AVKit.VideoPlayer` and `WKWebView`.
- **Reader & Stream Typography**: Added 5-level font weight selector (`300`–`700`) and unified Serif / Sans / Mono styling across the article stream and reader pane.
- **Toggleable Full-Text Extraction**: One-tap full-text extraction (`F`) with in-flight cancellation and one-tap restore to the original RSS summary/HTML.
- **Duplicate Title Deduplication**: Automatically removes repeated leading title headings from extracted full-text and RSS summaries.
- **Long-Press Image Blocking**: Long-press or right-click any repetitive promotional banner or thumbnail to mute it per-feed or globally, with Undo and review in Filter Studio.
- **Configurable Sync Limit & Notifications**: Added selectable `50 / 100 / 250 / 500` sync limits across local feeds and Inoreader (with continuation paging) plus per-feed macOS `UserNotifications`.
- **Redesigned App Icon**: Terracotta editorial card and ivory folded-page Retina `AppIcon.icns`.

## [1.1.0] - 2026-12-16

### Changed & Improved
- **Inoreader OAuth 2.0 Web Authorization**: Added loopback OAuth 2.0 listener (`http://localhost:19482/callback`), `folio://oauth` deep-link support, and automatic `refresh_token` renewal alongside ClientLogin and Bearer Token modes.
- **System Theme Following**: Automatically tracks macOS appearance (`effectiveAppearance`) to switch between paper themes and Obsidian OLED dark mode.
- **Blocked Content Archive**: Filter Studio now displays matched rule badges, highlighted context snippets, tap-to-read preview, and one-click `放行此文` (whitelist) recovery.
- **Zero Preset Data**: Removed all sample/mock data for a clean local-first onboarding experience.

## [1.0.0] - 2026-12-13

### Added
- **Native macOS 3-Column Editorial Reader**: Built with Swift, SwiftUI, and SQLite3 WAL with zero third-party dependencies and full keyboard navigation (`J`/`K`, `M`, `S`, `F`, `←`/`→`, `⌘R`, `⌘N`, `⌘,`).
- **Long-Press "Big Bang" Keyword Filtering**: Long-press titles or body paragraphs to segment CJK & Latin text into tappable chips (`CFStringTokenizer`), preview match counts live, and create single-feed or global rules with Undo.
- **Native WidgetKit Extension**: `FolioWidget.appex` providing Today's Briefing and 52-week Reading Heatmap desktop widgets.
- **WebDAV & OPML 2.0 Sync**: Full `folio-sync-v1.json` WebDAV sync plus OPML 2.0 and JSON snapshot import/export.
