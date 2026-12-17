import Foundation

public enum FeedSourceType: String, Codable, CaseIterable, Hashable {
    case local
    case inoreader
}

public struct Feed: Identifiable, Codable, Hashable {
    public var id: String
    public var title: String
    public var feedUrl: String
    public var siteUrl: String
    public var folder: String
    public var iconUrl: String?
    public var feedDescription: String
    public var autoFetchFullText: Bool
    public var notifyOnNewArticles: Bool
    public var sourceType: FeedSourceType
    public var inoreaderStreamId: String?
    public var lastSyncedAt: Int64
    public var sortOrder: Int

    public init(
        id: String = UUID().uuidString,
        title: String,
        feedUrl: String,
        siteUrl: String = "",
        folder: String = "精选订阅",
        iconUrl: String? = nil,
        feedDescription: String = "",
        autoFetchFullText: Bool = false,
        notifyOnNewArticles: Bool = false,
        sourceType: FeedSourceType = .local,
        inoreaderStreamId: String? = nil,
        lastSyncedAt: Int64 = 0,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.title = title
        self.feedUrl = feedUrl
        self.siteUrl = siteUrl
        self.folder = folder
        self.iconUrl = iconUrl
        self.feedDescription = feedDescription
        self.autoFetchFullText = autoFetchFullText
        self.notifyOnNewArticles = notifyOnNewArticles
        self.sourceType = sourceType
        self.inoreaderStreamId = inoreaderStreamId
        self.lastSyncedAt = lastSyncedAt
        self.sortOrder = sortOrder
    }
}

public struct Article: Identifiable, Codable, Hashable {
    public var id: String
    public var feedId: String
    public var title: String
    public var link: String
    public var author: String
    public var summary: String
    public var rawHtml: String
    public var fullTextHtml: String?
    public var isFullTextFetched: Bool
    public var coverImageUrl: String?
    public var publishedAt: Int64
    public var fetchedAt: Int64
    public var isRead: Bool
    public var isStarred: Bool
    public var wordCount: Int
    public var readingProgress: Double
    public var inoreaderItemId: String?

    public var displayHtml: String {
        if isFullTextFetched, let full = fullTextHtml, !full.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return full
        }
        return rawHtml.isEmpty ? summary : rawHtml
    }

    public var plainBodyText: String {
        HTMLPlainText.strip(displayHtml)
    }

    public var estimatedMinutes: Int {
        max(1, Int(ceil(Double(max(wordCount, 120)) / 320.0)))
    }
}

public enum FilterTarget: String, Codable, CaseIterable, Hashable {
    case title = "TITLE"
    case body = "BODY"
    case both = "BOTH"

    public var displayName: String {
        switch self {
        case .title: return "仅标题"
        case .body: return "仅正文"
        case .both: return "标题与正文"
        }
    }

    public var shortLabel: String {
        switch self {
        case .title: return "标题"
        case .body: return "正文"
        case .both: return "标题+正文"
        }
    }
}

public enum FilterScope: String, Codable, CaseIterable, Hashable {
    case global = "GLOBAL"
    case feed = "FEED"

    public var displayName: String {
        switch self {
        case .global: return "全局拦截"
        case .feed: return "仅当前订阅源"
        }
    }
}

public struct BlockedMatchDetail {
    public let rule: KeywordFilterRule
    public let matchedLocation: String
    public let snippet: String?
}

public struct KeywordFilterRule: Identifiable, Codable, Hashable {
    public var id: String
    public var keyword: String
    public var target: FilterTarget
    public var scope: FilterScope
    public var feedId: String?
    public var isCaseSensitive: Bool
    public var isEnabled: Bool
    public var hitCount: Int
    public var createdAt: Int64

    public init(
        id: String = UUID().uuidString,
        keyword: String,
        target: FilterTarget,
        scope: FilterScope,
        feedId: String? = nil,
        isCaseSensitive: Bool = false,
        isEnabled: Bool = true,
        hitCount: Int = 0,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.keyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        self.target = target
        self.scope = scope
        self.feedId = scope == .feed ? feedId : nil
        self.isCaseSensitive = isCaseSensitive
        self.isEnabled = isEnabled
        self.hitCount = hitCount
        self.createdAt = createdAt
    }

    public func matches(article: Article) -> Bool {
        matchDetail(article: article) != nil
    }

    public func matchDetail(article: Article) -> BlockedMatchDetail? {
        guard isEnabled, !keyword.isEmpty else { return nil }
        if scope == .feed, let targetFeedId = feedId, article.feedId != targetFeedId {
            return nil
        }
        let options: String.CompareOptions = isCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        if (target == .title || target == .both),
           article.title.range(of: keyword, options: options) != nil {
            return BlockedMatchDetail(rule: self, matchedLocation: "标题", snippet: nil)
        }
        if target == .body || target == .both {
            let body = article.plainBodyText
            if let r = body.range(of: keyword, options: options) {
                return BlockedMatchDetail(rule: self, matchedLocation: "正文", snippet: extractSnippet(in: body, range: r))
            }
            if let r = article.summary.range(of: keyword, options: options) {
                return BlockedMatchDetail(rule: self, matchedLocation: "摘要", snippet: extractSnippet(in: article.summary, range: r))
            }
        }
        return nil
    }

    private func extractSnippet(in text: String, range: Range<String.Index>) -> String {
        let start = text.index(range.lowerBound, offsetBy: -24, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 36, limitedBy: text.endIndex) ?? text.endIndex
        let prefix = start > text.startIndex ? "…" : ""
        let suffix = end < text.endIndex ? "…" : ""
        return prefix + text[start..<end].trimmingCharacters(in: .whitespacesAndNewlines) + suffix
    }
}

public struct DailyReadingStat: Identifiable, Codable, Hashable {
    public var id: String { dateKey }
    public var dateKey: String // YYYY-MM-DD
    public var readingSeconds: Int
    public var wordsRead: Int
    public var articlesRead: Int

    public init(dateKey: String, readingSeconds: Int = 0, wordsRead: Int = 0, articlesRead: Int = 0) {
        self.dateKey = dateKey
        self.readingSeconds = readingSeconds
        self.wordsRead = wordsRead
        self.articlesRead = articlesRead
    }
}

public struct FeedReadingBreakdown: Identifiable, Hashable {
    public var id: String { feedId }
    public var feedId: String
    public var feedTitle: String
    public var readingSeconds: Int
    public var wordsRead: Int
    public var articlesRead: Int
}

public enum ReaderThemeMode: String, Codable, CaseIterable, Hashable {
    case warmPaper = "warm_paper"
    case pureAlabaster = "pure_alabaster"
    case sepiaDusk = "sepia_dusk"
    case obsidianOLED = "obsidian_oled"

    public var displayName: String {
        switch self {
        case .warmPaper: return "纸墨"
        case .pureAlabaster: return "雪白"
        case .sepiaDusk: return "羊皮纸"
        case .obsidianOLED: return "深墨暗夜"
        }
    }
}

public enum ReaderFontFamily: String, Codable, CaseIterable, Hashable {
    case serif = "serif"
    case sans = "sans"
    case mono = "mono"

    public var displayName: String {
        switch self {
        case .serif: return "衬线"
        case .sans: return "无衬线"
        case .mono: return "等宽"
        }
    }
}

public enum ArticleDensity: String, Codable, CaseIterable, Hashable {
    case editorial = "editorial"
    case compact = "compact"
    case minimal = "minimal"

    public var displayName: String {
        switch self {
        case .editorial: return "杂志"
        case .compact: return "列表"
        case .minimal: return "纯标题"
        }
    }
}

public struct AppPreferences: Codable, Hashable {
    public var theme: ReaderThemeMode = .warmPaper
    public var followSystemTheme: Bool = false
    public var fontFamily: ReaderFontFamily = .serif
    public var fontSize: Double = 18
    public var fontWeight: Int = 400
    public var lineHeight: Double = 1.72
    public var articleDensity: ArticleDensity = .editorial
    public var syncArticleLimit: Int = 50
    public var autoSyncIntervalMinutes: Int = 30
    public var markReadOnScroll: Bool = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(ReaderThemeMode.self, forKey: .theme) ?? .warmPaper
        followSystemTheme = try c.decodeIfPresent(Bool.self, forKey: .followSystemTheme) ?? false
        fontFamily = try c.decodeIfPresent(ReaderFontFamily.self, forKey: .fontFamily) ?? .serif
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 18
        fontWeight = try c.decodeIfPresent(Int.self, forKey: .fontWeight) ?? 400
        lineHeight = try c.decodeIfPresent(Double.self, forKey: .lineHeight) ?? 1.72
        articleDensity = try c.decodeIfPresent(ArticleDensity.self, forKey: .articleDensity) ?? .editorial
        syncArticleLimit = try c.decodeIfPresent(Int.self, forKey: .syncArticleLimit) ?? 50
        autoSyncIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .autoSyncIntervalMinutes) ?? 30
        markReadOnScroll = try c.decodeIfPresent(Bool.self, forKey: .markReadOnScroll) ?? false
    }
}

public enum ReaderFontWeightOption: Int, CaseIterable, Hashable {
    case light = 300
    case regular = 400
    case medium = 500
    case semibold = 600
    case bold = 700

    public var label: String {
        switch self {
        case .light: return "细"
        case .regular: return "常规"
        case .medium: return "中等"
        case .semibold: return "半粗"
        case .bold: return "粗体"
        }
    }
}

public enum InoreaderAuthMode: String, Codable, CaseIterable, Hashable {
    case webOAuth = "web_oauth"
    case clientLogin = "client_login"
    case bearerToken = "bearer_token"

    public var displayName: String {
        switch self {
        case .webOAuth: return "网页授权"
        case .clientLogin: return "账号密码"
        case .bearerToken: return "Token"
        }
    }
}

public struct InoreaderConfig: Codable, Hashable {
    public var isEnabled: Bool = false
    public var authMode: InoreaderAuthMode = .webOAuth
    public var appId: String = ""
    public var appKey: String = ""
    public var redirectUri: String = "http://localhost:19482/callback"
    public var accessToken: String = ""
    public var refreshToken: String = ""
    public var tokenExpiresAt: Int64 = 0
    public var email: String = ""
    public var password: String = ""
    public var clientLoginAuthToken: String = ""
    public var lastSyncedAt: Int64 = 0

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        authMode = try c.decodeIfPresent(InoreaderAuthMode.self, forKey: .authMode) ?? .webOAuth
        appId = try c.decodeIfPresent(String.self, forKey: .appId) ?? ""
        appKey = try c.decodeIfPresent(String.self, forKey: .appKey) ?? ""
        redirectUri = try c.decodeIfPresent(String.self, forKey: .redirectUri) ?? "http://localhost:19482/callback"
        accessToken = try c.decodeIfPresent(String.self, forKey: .accessToken) ?? ""
        refreshToken = try c.decodeIfPresent(String.self, forKey: .refreshToken) ?? ""
        tokenExpiresAt = try c.decodeIfPresent(Int64.self, forKey: .tokenExpiresAt) ?? 0
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
        clientLoginAuthToken = try c.decodeIfPresent(String.self, forKey: .clientLoginAuthToken) ?? ""
        lastSyncedAt = try c.decodeIfPresent(Int64.self, forKey: .lastSyncedAt) ?? 0
    }
}

public struct WebDAVConfig: Codable, Hashable {
    public var isEnabled: Bool = false
    public var serverUrl: String = ""
    public var username: String = ""
    public var password: String = ""
    public var remotePath: String = "Folio/folio-sync-v1.json"
    public var lastSyncedAt: Int64 = 0

    public init() {}
}

public struct SyncFeedDTO: Codable, Hashable {
    public var id: String
    public var title: String
    public var feedUrl: String
    public var siteUrl: String
    public var folder: String
    public var iconUrl: String?
    public var autoFetchFullText: Bool
    public var notifyOnNewArticles: Bool
    public var sourceType: String
    public var inoreaderStreamId: String?

    public init(
        id: String,
        title: String,
        feedUrl: String,
        siteUrl: String = "",
        folder: String = "精选订阅",
        iconUrl: String? = nil,
        autoFetchFullText: Bool = false,
        notifyOnNewArticles: Bool = false,
        sourceType: String = "local",
        inoreaderStreamId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.feedUrl = feedUrl
        self.siteUrl = siteUrl
        self.folder = folder
        self.iconUrl = iconUrl
        self.autoFetchFullText = autoFetchFullText
        self.notifyOnNewArticles = notifyOnNewArticles
        self.sourceType = sourceType
        self.inoreaderStreamId = inoreaderStreamId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        feedUrl = try c.decode(String.self, forKey: .feedUrl)
        siteUrl = try c.decodeIfPresent(String.self, forKey: .siteUrl) ?? ""
        folder = try c.decodeIfPresent(String.self, forKey: .folder) ?? "精选订阅"
        iconUrl = try c.decodeIfPresent(String.self, forKey: .iconUrl)
        autoFetchFullText = try c.decodeIfPresent(Bool.self, forKey: .autoFetchFullText) ?? false
        notifyOnNewArticles = try c.decodeIfPresent(Bool.self, forKey: .notifyOnNewArticles) ?? false
        sourceType = try c.decodeIfPresent(String.self, forKey: .sourceType) ?? "local"
        inoreaderStreamId = try c.decodeIfPresent(String.self, forKey: .inoreaderStreamId)
    }
}

public struct BlockedImageRule: Identifiable, Codable, Hashable {
    public var id: String
    public var imageUrl: String
    public var normalizedKey: String
    public var feedId: String?
    public var createdAt: Int64

    public init(
        id: String = UUID().uuidString,
        imageUrl: String,
        normalizedKey: String? = nil,
        feedId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.imageUrl = imageUrl
        self.normalizedKey = normalizedKey ?? Self.normalizeImageUrlKey(imageUrl)
        self.feedId = feedId
        self.createdAt = createdAt
    }

    public func matches(url: String, articleFeedId: String) -> Bool {
        if let f = feedId, f != articleFeedId { return false }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        return trimmed == imageUrl.trimmingCharacters(in: .whitespacesAndNewlines) ||
            Self.normalizeImageUrlKey(trimmed) == normalizedKey
    }

    private static let trackingParams: Set<String> = [
        "t", "_t", "ts", "timestamp", "v", "cb", "cache", "random", "spm", "utm_source", "utm_medium", "utm_campaign"
    ]

    public static func normalizeImageUrlKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "#").first ?? ""
        var s = trimmed
        for prefix in ["https://", "http://", "//"] {
            if s.hasPrefix(prefix) {
                s = String(s.dropFirst(prefix.count))
                break
            }
        }
        let parts = s.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let base = String(parts[0]).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        guard parts.count > 1, !parts[1].isEmpty else { return base }
        let kept = parts[1].split(separator: "&").compactMap { item -> String? in
            let k = item.split(separator: "=", maxSplits: 1).first.map { String($0).lowercased() } ?? ""
            guard !k.isEmpty, !trackingParams.contains(k) else { return nil }
            return String(item)
        }.sorted()
        return kept.isEmpty ? base : "\(base)?\(kept.joined(separator: "&"))"
    }
}

public struct ImageBlockDraft: Identifiable {
    public let id = UUID()
    public var imageUrl: String
    public var article: Article
    public var feedTitle: String
}

public struct FolioSyncPayload: Codable {
    public var schemaVersion: Int
    public var exportedAt: Int64
    public var deviceName: String
    public var feeds: [SyncFeedDTO]
    public var filterRules: [KeywordFilterRule]
    public var blockedImages: [BlockedImageRule]
    public var unblockedArticleIds: [String]
    public var readArticleIds: [String]
    public var starredArticleIds: [String]
    public var dailyStats: [DailyReadingStat]
    public var preferences: AppPreferences

    public init(
        schemaVersion: Int,
        exportedAt: Int64,
        deviceName: String,
        feeds: [SyncFeedDTO],
        filterRules: [KeywordFilterRule],
        blockedImages: [BlockedImageRule] = [],
        unblockedArticleIds: [String] = [],
        readArticleIds: [String],
        starredArticleIds: [String],
        dailyStats: [DailyReadingStat],
        preferences: AppPreferences
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.deviceName = deviceName
        self.feeds = feeds
        self.filterRules = filterRules
        self.blockedImages = blockedImages
        self.unblockedArticleIds = unblockedArticleIds
        self.readArticleIds = readArticleIds
        self.starredArticleIds = starredArticleIds
        self.dailyStats = dailyStats
        self.preferences = preferences
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        exportedAt = try c.decodeIfPresent(Int64.self, forKey: .exportedAt) ?? 0
        deviceName = try c.decodeIfPresent(String.self, forKey: .deviceName) ?? ""
        feeds = try c.decodeIfPresent([SyncFeedDTO].self, forKey: .feeds) ?? []
        filterRules = try c.decodeIfPresent([KeywordFilterRule].self, forKey: .filterRules) ?? []
        blockedImages = try c.decodeIfPresent([BlockedImageRule].self, forKey: .blockedImages) ?? []
        unblockedArticleIds = try c.decodeIfPresent([String].self, forKey: .unblockedArticleIds) ?? []
        readArticleIds = try c.decodeIfPresent([String].self, forKey: .readArticleIds) ?? []
        starredArticleIds = try c.decodeIfPresent([String].self, forKey: .starredArticleIds) ?? []
        dailyStats = try c.decodeIfPresent([DailyReadingStat].self, forKey: .dailyStats) ?? []
        preferences = try c.decodeIfPresent(AppPreferences.self, forKey: .preferences) ?? AppPreferences()
    }
}

public struct WidgetArticleItem: Codable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public var feedTitle: String
    public var publishedAt: Int64
    public var estimatedMinutes: Int
    public var isStarred: Bool
}

public struct WidgetSnapshot: Codable {
    public var updatedAt: Int64
    public var unreadCount: Int
    public var todayReadingSeconds: Int
    public var todayWordsRead: Int
    public var totalReadingSeconds: Int
    public var totalWordsRead: Int
    public var currentStreakDays: Int
    public var topArticles: [WidgetArticleItem]
    public var dailyStats: [DailyReadingStat]
}

public struct KeywordBlockDraft: Identifiable {
    public let id = UUID()
    public var sourceText: String
    public var suggestedKeyword: String
    public var target: FilterTarget
    public var article: Article
    public var feedTitle: String
}

public enum SidebarDestination: Hashable {
    case today
    case allUnread
    case starred
    case allArticles
    case folder(String)
    case feed(String)
    case filterStudio
    case readingStats
}

public enum WordCounter {
    public static func count(_ text: String) -> Int {
        var cjkCount = 0
        var latinWords = 0
        var inWord = false

        for scalar in text.unicodeScalars {
            let v = scalar.value
            let isCJK = (0x4E00...0x9FFF).contains(v)
                || (0x3400...0x4DBF).contains(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v)
            if isCJK {
                cjkCount += 1
                inWord = false
            } else if CharacterSet.alphanumerics.contains(scalar) {
                if !inWord {
                    latinWords += 1
                    inWord = true
                }
            } else {
                inWord = false
            }
        }
        return cjkCount + latinWords
    }
}

public enum HTMLPlainText {
    private static let tagRegex = try! NSRegularExpression(pattern: "<[^>]+>", options: [])
    private static let spaceRegex = try! NSRegularExpression(pattern: "\\s+", options: [])

    public static func strip(_ html: String) -> String {
        guard !html.isEmpty else { return "" }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var text = tagRegex.stringByReplacingMatches(in: html, options: [], range: range, withTemplate: " ")
        text = decodeEntities(text)
        let r2 = NSRange(text.startIndex..<text.endIndex, in: text)
        text = spaceRegex.stringByReplacingMatches(in: text, options: [], range: r2, withTemplate: " ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decodeEntities(_ input: String) -> String {
        var s = input
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&mdash;", with: "—")
            .replacingOccurrences(of: "&ndash;", with: "–")
            .replacingOccurrences(of: "&hellip;", with: "…")
            .replacingOccurrences(of: "&ldquo;", with: "“")
            .replacingOccurrences(of: "&rdquo;", with: "”")

        let numRegex = try! NSRegularExpression(pattern: "&#(x?[0-9a-fA-F]+);", options: [])
        let matches = numRegex.matches(in: s, options: [], range: NSRange(s.startIndex..<s.endIndex, in: s))
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: s),
                  let codeRange = Range(match.range(at: 1), in: s) else { continue }
            let codeStr = String(s[codeRange])
            let codePoint: UInt32?
            if codeStr.lowercased().hasPrefix("x") {
                codePoint = UInt32(codeStr.dropFirst(), radix: 16)
            } else {
                codePoint = UInt32(codeStr, radix: 10)
            }
            if let cp = codePoint, let scalar = UnicodeScalar(cp) {
                s.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return s
    }
}

public enum KeywordTokenizer {
    public static func extractTokens(from text: String, maxCount: Int = 24) -> [String] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        var tokens: [String] = []
        var seen = Set<String>()

        let cfString = cleaned as CFString
        let range = CFRange(location: 0, length: CFStringGetLength(cfString))
        let tokenizer = CFStringTokenizerCreate(
            kCFAllocatorDefault,
            cfString,
            range,
            kCFStringTokenizerUnitWord,
            Locale(identifier: "zh_CN") as CFLocale
        )

        var tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        while tokenType != [] {
            let tokenRange = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if tokenRange.location != kCFNotFound, tokenRange.length > 0 {
                let nsRange = NSRange(location: tokenRange.location, length: tokenRange.length)
                if let swiftRange = Range(nsRange, in: cleaned) {
                    let word = String(cleaned[swiftRange]).trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
                    let lower = word.lowercased()
                    if word.count >= 2 && !seen.contains(lower) && !stopWords.contains(lower) {
                        seen.insert(lower)
                        tokens.append(word)
                        if tokens.count >= maxCount { break }
                    }
                }
            }
            tokenType = CFStringTokenizerAdvanceToNextToken(tokenizer)
        }

        if tokens.isEmpty {
            let fallback = cleaned.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }).map(String.init)
            for item in fallback where item.count >= 2 {
                if seen.insert(item.lowercased()).inserted {
                    tokens.append(item)
                }
            }
        }
        return tokens
    }

    private static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "are", "was", "have", "has", "not", "but", "you", "your",
        "的", "了", "和", "是", "在", "就", "都", "而", "及", "与", "着", "或", "一个", "我们", "你们", "他们", "可以", "这个", "那个"
    ]
}

public enum DateKeyFormatter {
    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        return df
    }()

    public static func key(for date: Date = Date()) -> String {
        formatter.string(from: date)
    }

    public static func date(from key: String) -> Date? {
        formatter.date(from: key)
    }

    public static func relativeString(from epochMs: Int64) -> String {
        let seconds = max(0, Int(Date().timeIntervalSince1970) - Int(epochMs / 1000))
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(seconds / 60) 分钟前" }
        if seconds < 86400 { return "\(seconds / 3600) 小时前" }
        if seconds < 86400 * 7 { return "\(seconds / 86400) 天前" }
        let df = DateFormatter()
        df.dateFormat = "MM月dd日"
        return df.string(from: Date(timeIntervalSince1970: Double(epochMs) / 1000.0))
    }

    public static func formatDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) 秒" }
        let mins = seconds / 60
        if mins < 60 { return "\(mins) 分钟" }
        let hrs = mins / 60
        let remMins = mins % 60
        return remMins == 0 ? "\(hrs) 小时" : "\(hrs) 小时 \(remMins) 分"
    }

    public static func formatWordCount(_ words: Int) -> String {
        if words >= 10000 {
            return String(format: "%.1f 万字", Double(words) / 10000.0)
        }
        return "\(words) 字"
    }
}
