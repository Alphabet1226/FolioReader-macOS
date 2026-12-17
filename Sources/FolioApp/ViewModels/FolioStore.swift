import Foundation
import SwiftUI
import AppKit
import Network
import UserNotifications
import WidgetKit

@MainActor
public final class FolioStore: ObservableObject {
    public let db = FolioDatabase()
    private let inoreaderService = InoreaderService()
    private let webdavService = WebDAVSyncService()

    @Published public var feeds: [Feed] = []
    @Published public var articles: [Article] = []
    @Published public var filterRules: [KeywordFilterRule] = []
    @Published public var blockedImages: [BlockedImageRule] = []
    @Published public var unblockedArticleIds: Set<String> = []
    @Published public var dailyStats: [DailyReadingStat] = []
    @Published public var feedStatsMap: [String: (seconds: Int, words: Int, articles: Int)] = [:]

    @Published public var preferences: AppPreferences = AppPreferences()
    @Published public var inoreaderConfig: InoreaderConfig = InoreaderConfig()
    @Published public var webdavConfig: WebDAVConfig = WebDAVConfig()
    @Published public var systemIsDark: Bool = false

    @Published public var destination: SidebarDestination = .today
    @Published public var selectedArticleId: String?
    @Published public var searchText: String = ""
    @Published public var showUnreadOnly: Bool = false
    @Published public var isSyncing: Bool = false
    @Published public var isFetchingFullText: Bool = false
    @Published public var isAuthorizingInoreader: Bool = false
    @Published public var statusToast: String?
    @Published public var lastUndoRule: KeywordFilterRule?
    @Published public var lastUndoBlockedImage: BlockedImageRule?

    @Published public var keywordBlockDraft: KeywordBlockDraft?
    @Published public var imageBlockDraft: ImageBlockDraft?
    @Published public var showAddFeedSheet: Bool = false
    @Published public var showSettingsSheet: Bool = false
    @Published public var editingFeed: Feed?

    @Published public var currentSessionSeconds: Int = 0
    private var timer: Timer?
    private var autoSyncTimer: Timer?
    private var fullTextTask: Task<Void, Never>?
    private var appearanceObservation: NSKeyValueObservation?
    private var oauthListener: NWListener?
    private var pendingOAuthConfig: InoreaderConfig?
    private var activeArticleIdForTimer: String?
    private var wordsCountedArticleIds = Set<String>()
    private var manualOriginalRestoredIds = Set<String>()
    private var lastUserActivityAt = Date()

    public var effectiveThemeMode: ReaderThemeMode {
        if preferences.followSystemTheme {
            if systemIsDark { return .obsidianOLED }
            return preferences.theme == .obsidianOLED ? .warmPaper : preferences.theme
        }
        return preferences.theme
    }

    public var palette: EditorialPalette {
        EditorialPalette.forMode(effectiveThemeMode)
    }

    public init() {
        loadFromDisk()
        observeSystemAppearance()
        startReadingTimer()
        rescheduleAutoSyncTimer()
        publishWidgetSnapshot()
    }

    private func observeSystemAppearance() {
        updateSystemDarkState()
        appearanceObservation = NSApp?.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            guard let store = self else { return }
            Task { @MainActor in
                store.updateSystemDarkState()
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let store = self else { return }
            Task { @MainActor in
                store.updateSystemDarkState()
            }
        }
    }

    private func updateSystemDarkState() {
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        systemIsDark = (style?.lowercased() == "dark")
    }

    public func loadFromDisk() {
        feeds = db.fetchFeeds()
        if let prefs = db.loadJSON("preferences", as: AppPreferences.self) {
            preferences = prefs
        }
        let fetchLimit = max(1000, preferences.syncArticleLimit * min(12, max(1, feeds.count)))
        articles = db.fetchArticles(limit: fetchLimit)
        filterRules = db.fetchFilterRules()
        if let imgs = db.loadJSON("blocked_images", as: [BlockedImageRule].self) {
            blockedImages = imgs
        }
        if let unblocked = db.loadJSON("unblocked_article_ids", as: [String].self) {
            unblockedArticleIds = Set(unblocked)
        }
        dailyStats = db.fetchDailyStats()
        feedStatsMap = db.fetchFeedStats()
        if let ino = db.loadJSON("inoreader_config", as: InoreaderConfig.self) {
            inoreaderConfig = ino
        }
        if let dav = db.loadJSON("webdav_config", as: WebDAVConfig.self) {
            webdavConfig = dav
        }
    }

    public func feed(for id: String) -> Feed? {
        feeds.first(where: { $0.id == id })
    }

    public func matchDetail(for article: Article) -> BlockedMatchDetail? {
        if unblockedArticleIds.contains(article.id) { return nil }
        for rule in filterRules where rule.isEnabled {
            if let detail = rule.matchDetail(article: article) {
                return detail
            }
        }
        return nil
    }

    public func matchingRule(for article: Article) -> KeywordFilterRule? {
        matchDetail(for: article)?.rule
    }

    public var mutedArticles: [(article: Article, detail: BlockedMatchDetail)] {
        articles.compactMap { article in
            if let detail = matchDetail(for: article) {
                return (article, detail)
            }
            return nil
        }
    }

    public func unblockArticle(id: String) {
        unblockedArticleIds.insert(id)
        db.saveJSON("unblocked_article_ids", value: Array(unblockedArticleIds))
        recalculateRuleHits()
        publishWidgetSnapshot()
        showToast("已放行该文章，已恢复至信息流")
    }

    public var visibleArticles: [Article] {
        let nowStartOfDay = Calendar.current.startOfDay(for: Date())
        let todayCutoffMs = Int64(nowStartOfDay.timeIntervalSince1970 * 1000)
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return articles.filter { article in
            if matchingRule(for: article) != nil { return false }

            switch destination {
            case .today:
                if article.publishedAt < todayCutoffMs && article.isRead { return false }
            case .allUnread:
                if article.isRead { return false }
            case .starred:
                if !article.isStarred { return false }
            case .allArticles, .filterStudio, .readingStats:
                break
            case .folder(let folderName):
                guard feed(for: article.feedId)?.folder == folderName else { return false }
            case .feed(let feedId):
                guard article.feedId == feedId else { return false }
            }

            if showUnreadOnly && article.isRead { return false }

            if !q.isEmpty {
                let hitTitle = article.title.localizedCaseInsensitiveContains(q)
                let hitSummary = article.summary.localizedCaseInsensitiveContains(q)
                let hitFeed = (feed(for: article.feedId)?.title ?? "").localizedCaseInsensitiveContains(q)
                if !hitTitle && !hitSummary && !hitFeed { return false }
            }

            return true
        }
    }

    public var selectedArticle: Article? {
        guard let id = selectedArticleId else { return nil }
        return articles.first(where: { $0.id == id })
    }

    public func unreadCount(for destination: SidebarDestination) -> Int {
        let nowStartOfDay = Calendar.current.startOfDay(for: Date())
        let todayCutoffMs = Int64(nowStartOfDay.timeIntervalSince1970 * 1000)

        return articles.filter { article in
            guard !article.isRead, matchingRule(for: article) == nil else { return false }
            switch destination {
            case .today: return article.publishedAt >= todayCutoffMs
            case .allUnread, .allArticles: return true
            case .starred: return article.isStarred
            case .folder(let folder): return feed(for: article.feedId)?.folder == folder
            case .feed(let feedId): return article.feedId == feedId
            case .filterStudio, .readingStats: return false
            }
        }.count
    }

    public var groupedFolders: [(folder: String, feeds: [Feed])] {
        let grouped = Dictionary(grouping: feeds, by: { $0.folder })
        return grouped.keys.sorted().map { key in
            (key, (grouped[key] ?? []).sorted(by: { $0.sortOrder < $1.sortOrder || $0.title < $1.title }))
        }
    }

    public func previewMatchCount(keyword: String, target: FilterTarget, scope: FilterScope, feedId: String?) -> Int {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let tempRule = KeywordFilterRule(keyword: trimmed, target: target, scope: scope, feedId: feedId)
        return articles.filter { tempRule.matches(article: $0) }.count
    }

    public func selectArticle(_ article: Article) {
        selectedArticleId = article.id
        activeArticleIdForTimer = article.id
        currentSessionSeconds = 0
        recordUserActivity()

        if !article.isRead {
            setRead(articleId: article.id, isRead: true)
        }

        if !wordsCountedArticleIds.contains(article.id) {
            wordsCountedArticleIds.insert(article.id)
            let wc = max(article.wordCount, WordCounter.count(article.plainBodyText))
            db.incrementDailyStat(
                dateKey: DateKeyFormatter.key(),
                addSeconds: 0,
                addWords: wc,
                addArticles: 1,
                feedId: article.feedId
            )
            refreshStatsFromDB()
        }

        if let feed = feed(for: article.feedId),
           feed.autoFetchFullText,
           !article.isFullTextFetched,
           !manualOriginalRestoredIds.contains(article.id),
           !article.link.isEmpty {
            Task {
                await fetchFullText(for: article.id, silent: true)
            }
        }
    }

    public func setRead(articleId: String, isRead: Bool) {
        guard let idx = articles.firstIndex(where: { $0.id == articleId }) else { return }
        articles[idx].isRead = isRead
        db.updateArticleReadState(id: articleId, isRead: isRead)
        publishWidgetSnapshot()

        if let itemId = articles[idx].inoreaderItemId, inoreaderConfig.isEnabled {
            Task {
                await inoreaderService.editTag(
                    config: inoreaderConfig,
                    itemId: itemId,
                    tag: "user/-/state/com.google/read",
                    add: isRead
                )
            }
        }
    }

    public func toggleStar(articleId: String) {
        guard let idx = articles.firstIndex(where: { $0.id == articleId }) else { return }
        let next = !articles[idx].isStarred
        articles[idx].isStarred = next
        db.updateArticleStarState(id: articleId, isStarred: next)
        publishWidgetSnapshot()

        if let itemId = articles[idx].inoreaderItemId, inoreaderConfig.isEnabled {
            Task {
                await inoreaderService.editTag(
                    config: inoreaderConfig,
                    itemId: itemId,
                    tag: "user/-/state/com.google/starred",
                    add: next
                )
            }
        }
    }

    public func markAllVisibleRead() {
        for article in visibleArticles where !article.isRead {
            setRead(articleId: article.id, isRead: true)
        }
        showToast("已将当前列表全部标为已读")
    }

    public func selectNextArticle(step: Int) {
        let list = visibleArticles
        guard !list.isEmpty else { return }
        if let current = selectedArticleId, let idx = list.firstIndex(where: { $0.id == current }) {
            let nextIdx = max(0, min(list.count - 1, idx + step))
            selectArticle(list[nextIdx])
        } else if let first = list.first {
            selectArticle(first)
        }
    }

    public func toggleFullText(for articleId: String) {
        if isFetchingFullText {
            fullTextTask?.cancel()
            fullTextTask = nil
            isFetchingFullText = false
            showToast("已取消提取全文")
            return
        }
        guard let idx = articles.firstIndex(where: { $0.id == articleId }) else { return }
        if articles[idx].isFullTextFetched {
            manualOriginalRestoredIds.insert(articleId)
            let raw = articles[idx].rawHtml.isEmpty ? articles[idx].summary : articles[idx].rawHtml
            let restoredWc = WordCounter.count(HTMLPlainText.strip(raw))
            articles[idx].isFullTextFetched = false
            articles[idx].wordCount = restoredWc
            db.restoreArticleOriginalContent(id: articleId, originalWordCount: restoredWc)
            showToast("已恢复原文样式")
        } else {
            manualOriginalRestoredIds.remove(articleId)
            fullTextTask?.cancel()
            fullTextTask = Task {
                await fetchFullText(for: articleId, silent: false)
            }
        }
    }

    public func fetchFullText(for articleId: String, silent: Bool = false) async {
        guard let idx = articles.firstIndex(where: { $0.id == articleId }) else { return }
        let link = articles[idx].link
        let articleTitle = articles[idx].title
        guard !link.isEmpty else {
            if !silent { showToast("该文章没有原始链接") }
            return
        }
        isFetchingFullText = true
        defer { isFetchingFullText = false }

        do {
            let result = try await FullTextExtractor.fetchAndExtract(from: link, articleTitle: articleTitle)
            if Task.isCancelled { return }
            if let currentIdx = articles.firstIndex(where: { $0.id == articleId }) {
                let prevWords = articles[currentIdx].wordCount
                articles[currentIdx].fullTextHtml = result.cleanHtml
                articles[currentIdx].isFullTextFetched = true
                articles[currentIdx].wordCount = max(prevWords, result.wordCount)
                if let img = result.leadImageUrl, articles[currentIdx].coverImageUrl == nil {
                    articles[currentIdx].coverImageUrl = img
                }
                db.updateArticleFullText(
                    id: articleId,
                    html: result.cleanHtml,
                    wordCount: articles[currentIdx].wordCount,
                    coverImageUrl: result.leadImageUrl
                )
                let delta = max(0, result.wordCount - prevWords)
                if delta > 50 && wordsCountedArticleIds.contains(articleId) {
                    db.incrementDailyStat(dateKey: DateKeyFormatter.key(), addSeconds: 0, addWords: delta, addArticles: 0, feedId: articles[currentIdx].feedId)
                    refreshStatsFromDB()
                }
            }
            if !silent { showToast("已提取干净全文 (\(result.wordCount) 字)") }
        } catch {
            if !silent && !(error is CancellationError) {
                showToast("全文提取失败：\(error.localizedDescription)")
            }
        }
    }

    public func isImageBlocked(url: String?, feedId: String) -> Bool {
        guard let u = url, !u.isEmpty else { return false }
        return blockedImages.contains(where: { $0.matches(url: u, articleFeedId: feedId) })
    }

    public func openImageBlocker(url: String, article: Article) {
        imageBlockDraft = ImageBlockDraft(
            imageUrl: url,
            article: article,
            feedTitle: feed(for: article.feedId)?.title ?? "当前订阅源"
        )
    }

    public func addBlockedImage(url: String, feedId: String?) {
        let rule = BlockedImageRule(imageUrl: url.trimmingCharacters(in: .whitespacesAndNewlines), feedId: feedId)
        blockedImages.removeAll(where: { $0.normalizedKey == rule.normalizedKey && $0.feedId == rule.feedId })
        blockedImages.insert(rule, at: 0)
        db.saveJSON("blocked_images", value: blockedImages)
        imageBlockDraft = nil
        lastUndoRule = nil
        lastUndoBlockedImage = rule
        let scopeLabel = feedId == nil ? "全局" : (feed(for: feedId ?? "")?.title ?? "当前源")
        showToast("已屏蔽此图片（\(scopeLabel)）", keepUndo: true)
    }

    public func undoLastBlockedImage() {
        guard let rule = lastUndoBlockedImage else { return }
        deleteBlockedImage(id: rule.id)
        lastUndoBlockedImage = nil
        showToast("已取消屏蔽图片")
    }

    public func deleteBlockedImage(id: String) {
        blockedImages.removeAll(where: { $0.id == id })
        db.saveJSON("blocked_images", value: blockedImages)
    }

    public func openKeywordBlocker(text: String, suggested: String? = nil, target: FilterTarget, article: Article) {
        let tokens = KeywordTokenizer.extractTokens(from: text)
        let initial = suggested?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword = (initial?.isEmpty == false ? initial! : (tokens.first ?? String(text.prefix(12))))
        keywordBlockDraft = KeywordBlockDraft(
            sourceText: text,
            suggestedKeyword: keyword,
            target: target,
            article: article,
            feedTitle: feed(for: article.feedId)?.title ?? "当前订阅源"
        )
    }

    public func addFilterRule(keyword: String, target: FilterTarget, scope: FilterScope, feedId: String?, isCaseSensitive: Bool = false) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        var rule = KeywordFilterRule(
            keyword: trimmed,
            target: target,
            scope: scope,
            feedId: feedId,
            isCaseSensitive: isCaseSensitive
        )
        let hits = articles.filter { rule.matches(article: $0) }.count
        rule.hitCount = hits
        db.upsertFilterRule(rule)
        filterRules.insert(rule, at: 0)
        lastUndoBlockedImage = nil
        lastUndoRule = rule

        if let sel = selectedArticle, rule.matches(article: sel) {
            selectedArticleId = visibleArticles.first?.id
        }

        let scopeLabel = scope == .global ? "全局" : (feed(for: feedId ?? "")?.title ?? "当前源")
        showToast("已拦截「\(trimmed)」(\(target.shortLabel) · \(scopeLabel))，隐藏了 \(hits) 篇文章", keepUndo: true)
        publishWidgetSnapshot()
    }

    public func undoLastFilterRule() {
        guard let rule = lastUndoRule else { return }
        deleteFilterRule(id: rule.id)
        lastUndoRule = nil
        showToast("已撤销拦截「\(rule.keyword)」")
    }

    public func toggleFilterRule(id: String) {
        guard let idx = filterRules.firstIndex(where: { $0.id == id }) else { return }
        filterRules[idx].isEnabled.toggle()
        db.upsertFilterRule(filterRules[idx])
        recalculateRuleHits()
        publishWidgetSnapshot()
    }

    public func updateFilterRule(_ rule: KeywordFilterRule) {
        db.upsertFilterRule(rule)
        if let idx = filterRules.firstIndex(where: { $0.id == rule.id }) {
            filterRules[idx] = rule
        } else {
            filterRules.insert(rule, at: 0)
        }
        recalculateRuleHits()
        publishWidgetSnapshot()
    }

    public func deleteFilterRule(id: String) {
        db.deleteFilterRule(id: id)
        filterRules.removeAll(where: { $0.id == id })
        publishWidgetSnapshot()
    }

    public func recalculateRuleHits() {
        for i in filterRules.indices {
            let hits = articles.filter { !unblockedArticleIds.contains($0.id) && filterRules[i].matches(article: $0) }.count
            if filterRules[i].hitCount != hits {
                filterRules[i].hitCount = hits
                db.upsertFilterRule(filterRules[i])
            }
        }
    }

    public func addLocalFeed(urlString: String, folder: String, autoFetchFullText: Bool, notifyOnNewArticles: Bool = false) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            showToast("订阅源链接格式不正确")
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        let feedId = RSSParser.stableId(feedId: "local", key: trimmed)
        do {
            var req = URLRequest(url: url, timeoutInterval: 20)
            req.setValue("FolioReader/1.2 (+https://folio.app)", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: req)
            let limit = max(10, min(500, preferences.syncArticleLimit))
            let parsed = RSSParser.parse(data: data, feedId: feedId, fallbackTitle: url.host ?? "新订阅源", feedUrl: trimmed, limit: limit)
            let newFeed = Feed(
                id: feedId,
                title: parsed.title,
                feedUrl: trimmed,
                siteUrl: parsed.siteUrl,
                folder: folder.isEmpty ? "精选订阅" : folder,
                feedDescription: parsed.description,
                autoFetchFullText: autoFetchFullText,
                notifyOnNewArticles: notifyOnNewArticles,
                sourceType: .local,
                lastSyncedAt: Int64(Date().timeIntervalSince1970 * 1000),
                sortOrder: feeds.count
            )
            db.upsertFeed(newFeed)
            db.upsertArticles(parsed.articles)
            feeds = db.fetchFeeds()
            let fetchLimit = max(1000, limit * min(12, max(1, feeds.count)))
            articles = db.fetchArticles(limit: fetchLimit)
            recalculateRuleHits()
            publishWidgetSnapshot()
            showToast("已订阅「\(newFeed.title)」(\(parsed.articles.count) 篇)")

            if autoFetchFullText {
                for art in parsed.articles.prefix(5) where !art.link.isEmpty {
                    await fetchFullText(for: art.id, silent: true)
                }
            }
        } catch {
            showToast("订阅失败：\(error.localizedDescription)")
        }
    }

    public func updateFeed(_ feed: Feed) {
        db.upsertFeed(feed)
        if let idx = feeds.firstIndex(where: { $0.id == feed.id }) {
            feeds[idx] = feed
        }
        showToast("已更新「\(feed.title)」配置")
    }

    public func toggleFeedAutoFullText(feedId: String) {
        guard let idx = feeds.firstIndex(where: { $0.id == feedId }) else { return }
        feeds[idx].autoFetchFullText.toggle()
        db.upsertFeed(feeds[idx])
        let state = feeds[idx].autoFetchFullText ? "已开启" : "已关闭"
        showToast("「\(feeds[idx].title)」自动获取全文\(state)")
    }

    public func toggleFeedNotify(feedId: String) {
        guard let idx = feeds.firstIndex(where: { $0.id == feedId }) else { return }
        feeds[idx].notifyOnNewArticles.toggle()
        db.upsertFeed(feeds[idx])
        if feeds[idx].notifyOnNewArticles {
            requestMacNotificationPermission()
        }
        let state = feeds[idx].notifyOnNewArticles ? "已开启" : "已关闭"
        showToast("「\(feeds[idx].title)」更新通知\(state)")
    }

    private func requestMacNotificationPermission() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func deliverNewArticleNotifications(_ newArticles: [Article]) {
        guard !newArticles.isEmpty, Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        let grouped = Dictionary(grouping: newArticles, by: \.feedId)
        for (fid, items) in grouped {
            guard let f = feed(for: fid), f.notifyOnNewArticles, let top = items.sorted(by: { $0.publishedAt > $1.publishedAt }).first else { continue }
            let content = UNMutableNotificationContent()
            content.title = items.count == 1 ? f.title : "\(f.title) (\(items.count) 篇更新)"
            content.body = items.count == 1 ? top.title : items.prefix(2).map(\.title).joined(separator: " · ")
            content.sound = .default
            content.userInfo = ["articleId": top.id]
            let req = UNNotificationRequest(identifier: "folio-\(fid)-\(top.id)", content: content, trigger: nil)
            center.add(req)
        }
    }

    public func deleteFeed(id: String) {
        db.deleteFeed(id: id)
        feeds.removeAll(where: { $0.id == id })
        articles.removeAll(where: { $0.feedId == id })
        if case .feed(let fid) = destination, fid == id {
            destination = .today
        }
        publishWidgetSnapshot()
        showToast("已退订该订阅源")
    }

    public func syncAllFeeds() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        var fetchedCount = 0
        var hadError = false
        let limit = max(10, min(500, preferences.syncArticleLimit))
        let existingIds = db.fetchExistingArticleIds()
        let previouslySyncedFeeds = Set(feeds.filter { $0.lastSyncedAt > 0 }.map(\.id))
        var newlyAdded: [Article] = []

        if inoreaderConfig.isEnabled {
            do {
                let inoResult = try await inoreaderService.sync(config: inoreaderConfig, existingFeeds: feeds, articleLimit: limit)
                inoreaderConfig = inoResult.updatedConfig
                db.saveJSON("inoreader_config", value: inoreaderConfig)
                for f in inoResult.feeds { db.upsertFeed(f) }
                db.upsertArticles(inoResult.articles)
                fetchedCount += inoResult.articles.count
                newlyAdded.append(contentsOf: inoResult.articles.filter { !existingIds.contains($0.id) && previouslySyncedFeeds.contains($0.feedId) })
            } catch {
                hadError = true
                showToast(error.localizedDescription)
            }
        }

        let localFeeds = feeds.filter { $0.sourceType == .local }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        await withTaskGroup(of: (Feed, [Article])?.self) { group in
            for feed in localFeeds {
                group.addTask {
                    guard let url = URL(string: feed.feedUrl) else { return nil }
                    var req = URLRequest(url: url, timeoutInterval: 18)
                    req.setValue("FolioReader/1.2", forHTTPHeaderField: "User-Agent")
                    guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
                    let parsed = RSSParser.parse(data: data, feedId: feed.id, fallbackTitle: feed.title, feedUrl: feed.feedUrl, limit: limit)
                    var updatedFeed = feed
                    updatedFeed.lastSyncedAt = nowMs
                    if updatedFeed.siteUrl.isEmpty { updatedFeed.siteUrl = parsed.siteUrl }
                    return (updatedFeed, parsed.articles)
                }
            }

            for await result in group {
                if let (updatedFeed, parsedArticles) = result {
                    db.upsertFeed(updatedFeed)
                    db.upsertArticles(parsedArticles)
                    fetchedCount += parsedArticles.count
                    newlyAdded.append(contentsOf: parsedArticles.filter { !existingIds.contains($0.id) && previouslySyncedFeeds.contains($0.feedId) })
                }
            }
        }

        feeds = db.fetchFeeds()
        let fetchLimit = max(1000, limit * min(12, max(1, feeds.count)))
        articles = db.fetchArticles(limit: fetchLimit)
        recalculateRuleHits()
        publishWidgetSnapshot()

        let notifiable = newlyAdded.filter { art in
            feed(for: art.feedId)?.notifyOnNewArticles == true && matchDetail(for: art) == nil
        }
        deliverNewArticleNotifications(notifiable)

        let autoFullFeeds = Set(feeds.filter(\.autoFetchFullText).map(\.id))
        let candidates = articles.filter {
            autoFullFeeds.contains($0.feedId) && !$0.isFullTextFetched && !manualOriginalRestoredIds.contains($0.id) && !$0.link.isEmpty
        }.prefix(6)
        for art in candidates {
            await fetchFullText(for: art.id, silent: true)
        }

        if !hadError { showToast("同步完成，获取 \(fetchedCount) 篇") }
    }

    public func startInoreaderWebOAuth(config: InoreaderConfig) {
        do {
            let state = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16)
            let authURL = try inoreaderService.buildAuthorizeURL(config: config, state: String(state))
            pendingOAuthConfig = config
            saveInoreaderConfig(config)

            if let redirect = URL(string: config.redirectUri.trimmingCharacters(in: .whitespacesAndNewlines)),
               redirect.host == "localhost" || redirect.host == "127.0.0.1" {
                let port = UInt16(redirect.port ?? 19482)
                startLoopbackOAuthServer(port: port, config: config)
            }
            NSWorkspace.shared.open(authURL)
            showToast("已打开浏览器，请在网页中点击允许授权")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func startLoopbackOAuthServer(port: UInt16, config: InoreaderConfig) {
        oauthListener?.cancel()
        guard let nwPort = NWEndpoint.Port(rawValue: port),
              let listener = try? NWListener(using: .tcp, on: nwPort) else { return }
        oauthListener = listener
        isAuthorizingInoreader = true

        listener.newConnectionHandler = { [weak self] conn in
            conn.start(queue: .global(qos: .userInitiated))
            conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                let reqStr = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let firstLine = reqStr.components(separatedBy: "\r\n").first ?? ""
                let path = firstLine.components(separatedBy: " ").dropFirst().first ?? ""
                let comps = URLComponents(string: "http://localhost:\(port)\(path)")
                let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value

                let html = code != nil
                    ? "<html><head><meta charset='utf-8'></head><body style='font-family:-apple-system;text-align:center;padding:48px'><h3>授权成功</h3><p>可关闭此页面并返回 Folio 阅笺</p></body></html>"
                    : "<html><head><meta charset='utf-8'></head><body style='font-family:-apple-system;text-align:center;padding:48px'><h3>授权未完成</h3></body></html>"
                let resp = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\n\r\n\(html)"
                conn.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in
                    conn.cancel()
                })

                Task { @MainActor in
                    self?.oauthListener?.cancel()
                    self?.oauthListener = nil
                    self?.isAuthorizingInoreader = false
                    if let code = code, !code.isEmpty {
                        await self?.completeInoreaderOAuth(config: config, code: code)
                    }
                }
            }
        }
        listener.start(queue: .global(qos: .userInitiated))
    }

    public func completeInoreaderOAuth(config: InoreaderConfig, code: String) async {
        do {
            let token = try await inoreaderService.exchangeOAuthCode(config: config, code: code)
            var updated = config
            updated.isEnabled = true
            updated.authMode = .webOAuth
            updated.accessToken = token.accessToken
            updated.refreshToken = token.refreshToken
            updated.tokenExpiresAt = token.expiresAtMs
            saveInoreaderConfig(updated)
            showSettingsSheet = false
            NSApp.activate(ignoringOtherApps: true)
            showToast("Inoreader 网页授权成功，正在同步…")
            await syncAllFeeds()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func savePreferences(_ next: AppPreferences) {
        let intervalChanged = preferences.autoSyncIntervalMinutes != next.autoSyncIntervalMinutes
        preferences = next
        db.saveJSON("preferences", value: next)
        if intervalChanged { rescheduleAutoSyncTimer() }
    }

    private func rescheduleAutoSyncTimer() {
        autoSyncTimer?.invalidate()
        autoSyncTimer = nil
        let mins = preferences.autoSyncIntervalMinutes
        guard mins > 0 else { return }
        autoSyncTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(mins * 60), repeats: true) { [weak self] _ in
            guard let store = self else { return }
            Task { @MainActor in
                await store.syncAllFeeds()
            }
        }
    }

    public func saveInoreaderConfig(_ next: InoreaderConfig) {
        var cleaned = next
        let credsChanged = inoreaderConfig.email != next.email || inoreaderConfig.password != next.password ||
            inoreaderConfig.appId != next.appId || inoreaderConfig.appKey != next.appKey
        if credsChanged && next.authMode == .clientLogin {
            cleaned.clientLoginAuthToken = ""
        }
        inoreaderConfig = cleaned
        db.saveJSON("inoreader_config", value: cleaned)
    }

    public func saveWebDAVConfig(_ next: WebDAVConfig) {
        webdavConfig = next
        db.saveJSON("webdav_config", value: next)
    }

    public func testWebDAV() async -> Result<String, Error> {
        do {
            let msg = try await webdavService.testConnection(config: webdavConfig)
            return .success(msg)
        } catch {
            return .failure(error)
        }
    }

    public func buildSyncPayload() -> FolioSyncPayload {
        let feedDTOs = feeds.map {
            SyncFeedDTO(
                id: $0.id,
                title: $0.title,
                feedUrl: $0.feedUrl,
                siteUrl: $0.siteUrl,
                folder: $0.folder,
                iconUrl: $0.iconUrl,
                autoFetchFullText: $0.autoFetchFullText,
                notifyOnNewArticles: $0.notifyOnNewArticles,
                sourceType: $0.sourceType.rawValue,
                inoreaderStreamId: $0.inoreaderStreamId
            )
        }
        return FolioSyncPayload(
            schemaVersion: 1,
            exportedAt: Int64(Date().timeIntervalSince1970 * 1000),
            deviceName: Host.current().localizedName ?? "Mac",
            feeds: feedDTOs,
            filterRules: filterRules,
            blockedImages: blockedImages,
            unblockedArticleIds: Array(unblockedArticleIds),
            readArticleIds: articles.filter(\.isRead).map(\.id),
            starredArticleIds: articles.filter(\.isStarred).map(\.id),
            dailyStats: dailyStats,
            preferences: preferences
        )
    }

    public func mergeSyncPayload(_ remote: FolioSyncPayload, replaceExisting: Bool = false) {
        let localByUrl = Dictionary(uniqueKeysWithValues: feeds.map { ($0.feedUrl, $0) })
        for dto in remote.feeds {
            if let existing = localByUrl[dto.feedUrl] {
                var merged = existing
                merged.title = dto.title
                merged.folder = dto.folder
                merged.autoFetchFullText = dto.autoFetchFullText
                merged.notifyOnNewArticles = dto.notifyOnNewArticles
                db.upsertFeed(merged)
            } else {
                db.upsertFeed(Feed(
                    id: dto.id,
                    title: dto.title,
                    feedUrl: dto.feedUrl,
                    siteUrl: dto.siteUrl,
                    folder: dto.folder,
                    iconUrl: dto.iconUrl,
                    autoFetchFullText: dto.autoFetchFullText,
                    notifyOnNewArticles: dto.notifyOnNewArticles,
                    sourceType: FeedSourceType(rawValue: dto.sourceType) ?? .local,
                    inoreaderStreamId: dto.inoreaderStreamId
                ))
            }
        }

        if replaceExisting {
            for r in filterRules { db.deleteFilterRule(id: r.id) }
        }
        let existingRuleKeys = Set(filterRules.map { "\($0.keyword.lowercased())|\($0.target.rawValue)|\($0.scope.rawValue)|\($0.feedId ?? "")" })
        for rule in remote.filterRules {
            let key = "\(rule.keyword.lowercased())|\(rule.target.rawValue)|\(rule.scope.rawValue)|\(rule.feedId ?? "")"
            if replaceExisting || !existingRuleKeys.contains(key) {
                db.upsertFilterRule(rule)
            }
        }

        if !remote.blockedImages.isEmpty {
            var mergedImgs = replaceExisting ? [] : blockedImages
            var seen = Set(mergedImgs.map { "\($0.normalizedKey)|\($0.feedId ?? "")" })
            for img in remote.blockedImages {
                let k = "\(img.normalizedKey)|\(img.feedId ?? "")"
                if seen.insert(k).inserted { mergedImgs.append(img) }
            }
            db.saveJSON("blocked_images", value: mergedImgs)
        }

        if !remote.unblockedArticleIds.isEmpty {
            unblockedArticleIds.formUnion(remote.unblockedArticleIds)
            db.saveJSON("unblocked_article_ids", value: Array(unblockedArticleIds))
        }

        let readSet = Set(remote.readArticleIds)
        let starSet = Set(remote.starredArticleIds)
        for art in articles {
            if readSet.contains(art.id) && !art.isRead {
                db.updateArticleReadState(id: art.id, isRead: true)
            }
            if starSet.contains(art.id) && !art.isStarred {
                db.updateArticleStarState(id: art.id, isStarred: true)
            }
        }

        for stat in remote.dailyStats {
            db.mergeDailyStat(stat)
        }

        if replaceExisting {
            savePreferences(remote.preferences)
        }

        loadFromDisk()
        recalculateRuleHits()
        publishWidgetSnapshot()
    }

    public func syncWithWebDAV() async {
        guard !webdavConfig.serverUrl.isEmpty else {
            showToast("请先配置 WebDAV 服务器地址")
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        do {
            if let remote = try await webdavService.downloadPayload(config: webdavConfig) {
                mergeSyncPayload(remote, replaceExisting: false)
            }
            let mergedPayload = buildSyncPayload()
            try await webdavService.uploadPayload(mergedPayload, config: webdavConfig)
            webdavConfig.lastSyncedAt = Int64(Date().timeIntervalSince1970 * 1000)
            db.saveJSON("webdav_config", value: webdavConfig)
            showToast("WebDAV 双向同步成功")
        } catch {
            showToast("WebDAV 同步失败：\(error.localizedDescription)")
        }
    }

    public func exportConfigJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(buildSyncPayload())
    }

    public func importConfigJSONData(_ data: Data, replace: Bool = false) throws {
        let payload = try JSONDecoder().decode(FolioSyncPayload.self, from: data)
        mergeSyncPayload(payload, replaceExisting: replace)
        showToast("已成功导入配置与阅读数据（\(payload.feeds.count) 个源，\(payload.filterRules.count) 条拦截规则）")
    }

    public func exportOPMLString() -> String {
        OPMLCodec.export(feeds: feeds)
    }

    public func importOPMLData(_ data: Data) {
        let imported = OPMLCodec.parse(data: data)
        guard !imported.isEmpty else {
            showToast("OPML 文件中未识别到有效订阅源")
            return
        }
        for f in imported { db.upsertFeed(f) }
        feeds = db.fetchFeeds()
        showToast("已从 OPML 导入 \(imported.count) 个订阅源")
        Task { await syncAllFeeds() }
    }

    public func recordUserActivity() {
        lastUserActivityAt = Date()
    }

    private func startReadingTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let store = self else { return }
            Task { @MainActor in
                store.tickReadingTimer()
            }
        }
    }

    private func tickReadingTimer() {
        guard NSApp.isActive,
              let artId = activeArticleIdForTimer,
              selectedArticleId == artId,
              destination != .filterStudio && destination != .readingStats else { return }

        if Date().timeIntervalSince(lastUserActivityAt) > 60 { return }

        currentSessionSeconds += 1
        if currentSessionSeconds % 5 == 0 {
            let feedId = articles.first(where: { $0.id == artId })?.feedId
            db.incrementDailyStat(dateKey: DateKeyFormatter.key(), addSeconds: 5, addWords: 0, addArticles: 0, feedId: feedId)
            refreshStatsFromDB()
        }
    }

    public func refreshStatsFromDB() {
        dailyStats = db.fetchDailyStats()
        feedStatsMap = db.fetchFeedStats()
        publishWidgetSnapshot()
    }

    public var totalReadingSeconds: Int {
        dailyStats.reduce(0) { $0 + $1.readingSeconds }
    }

    public var totalWordsRead: Int {
        dailyStats.reduce(0) { $0 + $1.wordsRead }
    }

    public var totalArticlesRead: Int {
        dailyStats.reduce(0) { $0 + $1.articlesRead }
    }

    public var todayStat: DailyReadingStat {
        let key = DateKeyFormatter.key()
        return dailyStats.first(where: { $0.dateKey == key }) ?? DailyReadingStat(dateKey: key)
    }

    public var currentStreakDays: Int {
        let activeKeys = Set(dailyStats.filter { $0.readingSeconds > 0 || $0.wordsRead > 0 }.map(\.dateKey))
        let cal = Calendar.current
        var streak = 0
        var cursor = Date()
        if !activeKeys.contains(DateKeyFormatter.key(for: cursor)) {
            if let yesterday = cal.date(byAdding: .day, value: -1, to: cursor),
               activeKeys.contains(DateKeyFormatter.key(for: yesterday)) {
                cursor = yesterday
            } else {
                return 0
            }
        }
        while activeKeys.contains(DateKeyFormatter.key(for: cursor)) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    public var longestStreakDays: Int {
        let sortedDates = dailyStats
            .filter { $0.readingSeconds > 0 || $0.wordsRead > 0 }
            .compactMap { DateKeyFormatter.date(from: $0.dateKey) }
            .sorted()
        guard !sortedDates.isEmpty else { return 0 }
        let cal = Calendar.current
        var best = 1
        var current = 1
        for i in 1..<sortedDates.count {
            if let diff = cal.dateComponents([.day], from: sortedDates[i - 1], to: sortedDates[i]).day, diff == 1 {
                current += 1
                best = max(best, current)
            } else if sortedDates[i] != sortedDates[i - 1] {
                current = 1
            }
        }
        return best
    }

    public var topFeedBreakdowns: [FeedReadingBreakdown] {
        feedStatsMap.compactMap { (fid, val) in
            guard let f = feed(for: fid) else { return nil }
            return FeedReadingBreakdown(
                feedId: fid,
                feedTitle: f.title,
                readingSeconds: val.seconds,
                wordsRead: val.words,
                articlesRead: val.articles
            )
        }.sorted(by: { $0.readingSeconds > $1.readingSeconds })
    }

    public var literaryMilestoneText: String {
        let w = Double(totalWordsRead)
        if w < 20000 {
            return String(format: "相当于 %.2f 本《小王子》", w / 20000.0)
        } else if w < 100000 {
            return String(format: "相当于 %.1f 本《老人与海》", w / 30000.0)
        } else {
            return String(format: "相当于 %.2f 部《三体》", w / 200000.0)
        }
    }

    public func publishWidgetSnapshot() {
        let unreadArticles = articles.filter { !$0.isRead && matchingRule(for: $0) == nil }
        let topItems = unreadArticles.prefix(6).map { art in
            WidgetArticleItem(
                id: art.id,
                title: art.title,
                feedTitle: feed(for: art.feedId)?.title ?? "订阅源",
                publishedAt: art.publishedAt,
                estimatedMinutes: art.estimatedMinutes,
                isStarred: art.isStarred
            )
        }

        let snapshot = WidgetSnapshot(
            updatedAt: Int64(Date().timeIntervalSince1970 * 1000),
            unreadCount: unreadArticles.count,
            todayReadingSeconds: todayStat.readingSeconds,
            todayWordsRead: todayStat.wordsRead,
            totalReadingSeconds: totalReadingSeconds,
            totalWordsRead: totalWordsRead,
            currentStreakDays: currentStreakDays,
            topArticles: Array(topItems),
            dailyStats: Array(dailyStats.suffix(120))
        )
        db.writeWidgetSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    public func handleDeepLink(_ url: URL) {
        guard url.scheme == "folio" else { return }
        if url.host == "article" {
            let artId = url.lastPathComponent
            if let art = articles.first(where: { $0.id == artId }) {
                destination = .allArticles
                selectArticle(art)
            }
        } else if url.host == "stats" {
            destination = .readingStats
        } else if url.host == "oauth" {
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            if let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value, !code.isEmpty {
                let cfg = pendingOAuthConfig ?? inoreaderConfig
                Task { await completeInoreaderOAuth(config: cfg, code: code) }
            }
        }
    }

    public func showToast(_ message: String, keepUndo: Bool = false) {
        if !keepUndo {
            lastUndoRule = nil
            lastUndoBlockedImage = nil
        }
        withAnimation(.easeOut(duration: 0.2)) {
            statusToast = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard self?.statusToast == message else { return }
            withAnimation(.easeIn(duration: 0.25)) {
                self?.statusToast = nil
                self?.lastUndoRule = nil
                self?.lastUndoBlockedImage = nil
            }
        }
    }
}
