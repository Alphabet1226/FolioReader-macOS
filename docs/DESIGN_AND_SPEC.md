# Folio Reader for macOS — Editorial Design System & Sync Protocol

## 1. Visual Identity & Design Tokens

| Token | Warm Paper (Default) | Pure Alabaster | Sepia Dusk | Obsidian OLED |
|---|---|---|---|---|
| `canvas` | `#FAF8F4` | `#FFFFFF` | `#F4ECD8` | `#0D0E10` |
| `surface` | `#FFFFFF` | `#F8F9FA` | `#EFE5CC` | `#16181C` |
| `elevated` | `#F2EEE6` | `#EFF1F4` | `#E6DAC0` | `#1F2228` |
| `inkPrimary` | `#181715` | `#111315` | `#3B2F23` | `#ECEAE4` |
| `inkSecondary` | `#625E56` | `#5B6068` | `#6F5E4B` | `#9E9B93` |
| `inkMuted` | `#989288` | `#8F959F` | `#998874` | `#6B6964` |
| `hairline` | `#E8E3D9` | `#E6E8EC` | `#DDD0B5` | `#272A31` |
| `accent` | `#B8502C` | `#0F62FE` | `#9C4A22` | `#E07A54` |
| `heatmap0` | `#ECE8DF` | `#EBEDF0` | `#E4D8BE` | `#1C2026` |
| `heatmap1` | `#CFEAD8` | `#9BE9A8` | `#CFE0BF` | `#0E4429` |
| `heatmap2` | `#7FC99B` | `#40C463` | `#84B67A` | `#006D32` |
| `heatmap3` | `#3A9A65` | `#30A14E` | `#458650` | `#26A641` |
| `heatmap4` | `#1B6E43` | `#216E39` | `#235A34` | `#39D353` |

## 2. Shared Sync Schema (`folio-sync-v1`)

Used by WebDAV sync (`folio-sync-v1.json`) and manual JSON Import/Export:

```json
{
  "schemaVersion": 1,
  "exportedAt": 1765616809000,
  "deviceName": "MacBook Pro",
  "feeds": [
    {
      "id": "uuid-or-url-hash",
      "title": "Feed Title",
      "feedUrl": "https://example.com/rss.xml",
      "siteUrl": "https://example.com",
      "folder": "深度阅读",
      "iconUrl": "https://example.com/favicon.ico",
      "autoFetchFullText": true,
      "notifyOnNewArticles": false,
      "sourceType": "local",
      "inoreaderStreamId": null
    }
  ],
  "filterRules": [
    {
      "id": "uuid",
      "keyword": "推广",
      "target": "TITLE",
      "scope": "GLOBAL",
      "feedId": null,
      "isCaseSensitive": false,
      "isEnabled": true,
      "hitCount": 14,
      "createdAt": 1765600000000
    }
  ],
  "blockedImages": [
    {
      "id": "uuid",
      "imageUrl": "https://example.com/promo-banner.png",
      "normalizedKey": "example.com/promo-banner.png",
      "feedId": "feed-id-or-null",
      "createdAt": 1765600000000
    }
  ],
  "readArticleIds": ["article-id-1"],
  "starredArticleIds": ["article-id-2"],
  "dailyStats": [
    {
      "dateKey": "2026-12-13",
      "readingSeconds": 1840,
      "wordsRead": 9420,
      "articlesRead": 5
    }
  ],
  "preferences": {
    "theme": "warm_paper",
    "followSystemTheme": false,
    "fontFamily": "serif",
    "fontSize": 18,
    "fontWeight": 400,
    "lineHeight": 1.72,
    "articleDensity": "editorial",
    "syncArticleLimit": 50,
    "autoSyncIntervalMinutes": 30,
    "markReadOnScroll": false
  }
}
```
