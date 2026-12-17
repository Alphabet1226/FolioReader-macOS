import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class FolioDatabase {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.folio.reader.db", qos: .userInitiated)
    public let appSupportDir: URL
    public let widgetSnapshotURL: URL

    public init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("FolioReader", isDirectory: true)
        try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        self.appSupportDir = base
        self.widgetSnapshotURL = base.appendingPathComponent("widget-snapshot.json")

        let dbPath = base.appendingPathComponent("folio.sqlite").path
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            print("FolioDatabase: Failed to open database at \(dbPath)")
        }
        setupTables()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    private func exec(_ sql: String) {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            if let errMsg = errMsg {
                print("SQLite error: \(String(cString: errMsg)) for SQL: \(sql.prefix(120))")
                sqlite3_free(errMsg)
            }
        }
    }

    private func setupTables() {
        exec("PRAGMA journal_mode = WAL;")
        exec("PRAGMA foreign_keys = ON;")

        exec("""
        CREATE TABLE IF NOT EXISTS feeds (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            feed_url TEXT NOT NULL UNIQUE,
            site_url TEXT NOT NULL DEFAULT '',
            folder TEXT NOT NULL DEFAULT '精选订阅',
            icon_url TEXT,
            description TEXT NOT NULL DEFAULT '',
            auto_fetch_full_text INTEGER NOT NULL DEFAULT 0,
            notify_on_new_articles INTEGER NOT NULL DEFAULT 0,
            source_type TEXT NOT NULL DEFAULT 'local',
            inoreader_stream_id TEXT,
            last_synced_at INTEGER NOT NULL DEFAULT 0,
            sort_order INTEGER NOT NULL DEFAULT 0
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS articles (
            id TEXT PRIMARY KEY,
            feed_id TEXT NOT NULL,
            title TEXT NOT NULL,
            link TEXT NOT NULL,
            author TEXT NOT NULL DEFAULT '',
            summary TEXT NOT NULL DEFAULT '',
            raw_html TEXT NOT NULL DEFAULT '',
            full_text_html TEXT,
            is_full_text_fetched INTEGER NOT NULL DEFAULT 0,
            cover_image_url TEXT,
            published_at INTEGER NOT NULL,
            fetched_at INTEGER NOT NULL,
            is_read INTEGER NOT NULL DEFAULT 0,
            is_starred INTEGER NOT NULL DEFAULT 0,
            word_count INTEGER NOT NULL DEFAULT 0,
            reading_progress REAL NOT NULL DEFAULT 0.0,
            inoreader_item_id TEXT,
            FOREIGN KEY(feed_id) REFERENCES feeds(id) ON DELETE CASCADE
        );
        """)
        exec("CREATE INDEX IF NOT EXISTS idx_articles_feed_pub ON articles(feed_id, published_at DESC);")
        exec("CREATE INDEX IF NOT EXISTS idx_articles_pub ON articles(published_at DESC);")

        exec("""
        CREATE TABLE IF NOT EXISTS filter_rules (
            id TEXT PRIMARY KEY,
            keyword TEXT NOT NULL,
            target TEXT NOT NULL,
            scope TEXT NOT NULL,
            feed_id TEXT,
            is_case_sensitive INTEGER NOT NULL DEFAULT 0,
            is_enabled INTEGER NOT NULL DEFAULT 1,
            hit_count INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS daily_stats (
            date_key TEXT PRIMARY KEY,
            reading_seconds INTEGER NOT NULL DEFAULT 0,
            words_read INTEGER NOT NULL DEFAULT 0,
            articles_read INTEGER NOT NULL DEFAULT 0
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS feed_stats (
            feed_id TEXT PRIMARY KEY,
            reading_seconds INTEGER NOT NULL DEFAULT 0,
            words_read INTEGER NOT NULL DEFAULT 0,
            articles_read INTEGER NOT NULL DEFAULT 0
        );
        """)

        exec("""
        CREATE TABLE IF NOT EXISTS kv_store (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );
        """)

        if !hasColumn(table: "feeds", column: "notify_on_new_articles") {
            exec("ALTER TABLE feeds ADD COLUMN notify_on_new_articles INTEGER NOT NULL DEFAULT 0;")
        }
    }

    private func hasColumn(table: String, column: String) -> Bool {
        let sql = "PRAGMA table_info(\(table));"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        while sqlite3_step(stmt) == SQLITE_ROW {
            if colText(stmt, 1) == column { return true }
        }
        return false
    }

    public func loadJSON<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        queue.sync {
            let sql = "SELECT value FROM kv_store WHERE key = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
            sqlite3_bind_text(stmt, 1, key, -1, SQLITE_TRANSIENT)
            guard sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) else { return nil }
            let jsonStr = String(cString: cStr)
            guard let data = jsonStr.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(type, from: data)
        }
    }

    public func saveJSON<T: Encodable>(_ key: String, value: T) {
        queue.sync {
            guard let data = try? JSONEncoder().encode(value),
                  let jsonStr = String(data: data, encoding: .utf8) else { return }
            let sql = "INSERT OR REPLACE INTO kv_store (key, value) VALUES (?, ?);"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_text(stmt, 1, key, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, jsonStr, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
    }

    public func fetchFeeds() -> [Feed] {
        queue.sync {
            var results: [Feed] = []
            let sql = """
            SELECT id, title, feed_url, site_url, folder, icon_url, description,
                   auto_fetch_full_text, notify_on_new_articles, source_type, inoreader_stream_id, last_synced_at, sort_order
            FROM feeds ORDER BY folder ASC, sort_order ASC, title ASC;
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(stmt) == SQLITE_ROW {
                let feed = Feed(
                    id: colText(stmt, 0),
                    title: colText(stmt, 1),
                    feedUrl: colText(stmt, 2),
                    siteUrl: colText(stmt, 3),
                    folder: colText(stmt, 4),
                    iconUrl: colOptionalText(stmt, 5),
                    feedDescription: colText(stmt, 6),
                    autoFetchFullText: sqlite3_column_int(stmt, 7) != 0,
                    notifyOnNewArticles: sqlite3_column_int(stmt, 8) != 0,
                    sourceType: FeedSourceType(rawValue: colText(stmt, 9)) ?? .local,
                    inoreaderStreamId: colOptionalText(stmt, 10),
                    lastSyncedAt: sqlite3_column_int64(stmt, 11),
                    sortOrder: Int(sqlite3_column_int(stmt, 12))
                )
                results.append(feed)
            }
            return results
        }
    }

    public func upsertFeed(_ feed: Feed) {
        queue.sync {
            let sql = """
            INSERT INTO feeds (id, title, feed_url, site_url, folder, icon_url, description,
                               auto_fetch_full_text, notify_on_new_articles, source_type, inoreader_stream_id, last_synced_at, sort_order)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                title = excluded.title,
                feed_url = excluded.feed_url,
                site_url = excluded.site_url,
                folder = excluded.folder,
                icon_url = COALESCE(excluded.icon_url, feeds.icon_url),
                description = excluded.description,
                auto_fetch_full_text = excluded.auto_fetch_full_text,
                notify_on_new_articles = excluded.notify_on_new_articles,
                source_type = excluded.source_type,
                inoreader_stream_id = COALESCE(excluded.inoreader_stream_id, feeds.inoreader_stream_id),
                last_synced_at = excluded.last_synced_at,
                sort_order = excluded.sort_order;
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, feed.id)
            bindText(stmt, 2, feed.title)
            bindText(stmt, 3, feed.feedUrl)
            bindText(stmt, 4, feed.siteUrl)
            bindText(stmt, 5, feed.folder)
            bindOptionalText(stmt, 6, feed.iconUrl)
            bindText(stmt, 7, feed.feedDescription)
            sqlite3_bind_int(stmt, 8, feed.autoFetchFullText ? 1 : 0)
            sqlite3_bind_int(stmt, 9, feed.notifyOnNewArticles ? 1 : 0)
            bindText(stmt, 10, feed.sourceType.rawValue)
            bindOptionalText(stmt, 11, feed.inoreaderStreamId)
            sqlite3_bind_int64(stmt, 12, feed.lastSyncedAt)
            sqlite3_bind_int(stmt, 13, Int32(feed.sortOrder))
            sqlite3_step(stmt)
        }
    }

    public func deleteFeed(id: String) {
        queue.sync {
            let sql = "DELETE FROM feeds WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, id)
            sqlite3_step(stmt)
        }
    }

    public func fetchArticles(limit: Int = 800) -> [Article] {
        queue.sync {
            var results: [Article] = []
            let sql = """
            SELECT id, feed_id, title, link, author, summary, raw_html, full_text_html,
                   is_full_text_fetched, cover_image_url, published_at, fetched_at,
                   is_read, is_starred, word_count, reading_progress, inoreader_item_id
            FROM articles ORDER BY published_at DESC LIMIT ?;
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
            sqlite3_bind_int(stmt, 1, Int32(limit))
            while sqlite3_step(stmt) == SQLITE_ROW {
                let article = Article(
                    id: colText(stmt, 0),
                    feedId: colText(stmt, 1),
                    title: colText(stmt, 2),
                    link: colText(stmt, 3),
                    author: colText(stmt, 4),
                    summary: colText(stmt, 5),
                    rawHtml: colText(stmt, 6),
                    fullTextHtml: colOptionalText(stmt, 7),
                    isFullTextFetched: sqlite3_column_int(stmt, 8) != 0,
                    coverImageUrl: colOptionalText(stmt, 9),
                    publishedAt: sqlite3_column_int64(stmt, 10),
                    fetchedAt: sqlite3_column_int64(stmt, 11),
                    isRead: sqlite3_column_int(stmt, 12) != 0,
                    isStarred: sqlite3_column_int(stmt, 13) != 0,
                    wordCount: Int(sqlite3_column_int(stmt, 14)),
                    readingProgress: sqlite3_column_double(stmt, 15),
                    inoreaderItemId: colOptionalText(stmt, 16)
                )
                results.append(article)
            }
            return results
        }
    }

    public func upsertArticles(_ articles: [Article]) {
        guard !articles.isEmpty else { return }
        queue.sync {
            exec("BEGIN TRANSACTION;")
            let sql = """
            INSERT INTO articles (
                id, feed_id, title, link, author, summary, raw_html, full_text_html,
                is_full_text_fetched, cover_image_url, published_at, fetched_at,
                is_read, is_starred, word_count, reading_progress, inoreader_item_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                title = excluded.title,
                summary = CASE WHEN length(excluded.summary) > length(articles.summary) THEN excluded.summary ELSE articles.summary END,
                raw_html = CASE WHEN length(excluded.raw_html) > length(articles.raw_html) THEN excluded.raw_html ELSE articles.raw_html END,
                full_text_html = COALESCE(excluded.full_text_html, articles.full_text_html),
                is_full_text_fetched = MAX(articles.is_full_text_fetched, excluded.is_full_text_fetched),
                cover_image_url = COALESCE(excluded.cover_image_url, articles.cover_image_url),
                word_count = MAX(articles.word_count, excluded.word_count),
                inoreader_item_id = COALESCE(excluded.inoreader_item_id, articles.inoreader_item_id);
            """
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                for a in articles {
                    sqlite3_reset(stmt)
                    bindText(stmt, 1, a.id)
                    bindText(stmt, 2, a.feedId)
                    bindText(stmt, 3, a.title)
                    bindText(stmt, 4, a.link)
                    bindText(stmt, 5, a.author)
                    bindText(stmt, 6, a.summary)
                    bindText(stmt, 7, a.rawHtml)
                    bindOptionalText(stmt, 8, a.fullTextHtml)
                    sqlite3_bind_int(stmt, 9, a.isFullTextFetched ? 1 : 0)
                    bindOptionalText(stmt, 10, a.coverImageUrl)
                    sqlite3_bind_int64(stmt, 11, a.publishedAt)
                    sqlite3_bind_int64(stmt, 12, a.fetchedAt)
                    sqlite3_bind_int(stmt, 13, a.isRead ? 1 : 0)
                    sqlite3_bind_int(stmt, 14, a.isStarred ? 1 : 0)
                    sqlite3_bind_int(stmt, 15, Int32(a.wordCount))
                    sqlite3_bind_double(stmt, 16, a.readingProgress)
                    bindOptionalText(stmt, 17, a.inoreaderItemId)
                    sqlite3_step(stmt)
                }
            }
            sqlite3_finalize(stmt)
            exec("COMMIT;")
        }
    }

    public func updateArticleReadState(id: String, isRead: Bool) {
        queue.sync {
            let sql = "UPDATE articles SET is_read = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_int(stmt, 1, isRead ? 1 : 0)
            bindText(stmt, 2, id)
            sqlite3_step(stmt)
        }
    }

    public func updateArticleStarState(id: String, isStarred: Bool) {
        queue.sync {
            let sql = "UPDATE articles SET is_starred = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_int(stmt, 1, isStarred ? 1 : 0)
            bindText(stmt, 2, id)
            sqlite3_step(stmt)
        }
    }

    public func updateArticleFullText(id: String, html: String, wordCount: Int, coverImageUrl: String?) {
        queue.sync {
            let sql = """
            UPDATE articles
            SET full_text_html = ?, is_full_text_fetched = 1, word_count = ?, cover_image_url = COALESCE(?, cover_image_url)
            WHERE id = ?;
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, html)
            sqlite3_bind_int(stmt, 2, Int32(wordCount))
            bindOptionalText(stmt, 3, coverImageUrl)
            bindText(stmt, 4, id)
            sqlite3_step(stmt)
        }
    }

    public func restoreArticleOriginalContent(id: String, originalWordCount: Int) {
        queue.sync {
            let sql = "UPDATE articles SET is_full_text_fetched = 0, word_count = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_int(stmt, 1, Int32(originalWordCount))
            bindText(stmt, 2, id)
            sqlite3_step(stmt)
        }
    }

    public func fetchExistingArticleIds() -> Set<String> {
        queue.sync {
            var set = Set<String>()
            let sql = "SELECT id FROM articles;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return set }
            while sqlite3_step(stmt) == SQLITE_ROW {
                set.insert(colText(stmt, 0))
            }
            return set
        }
    }

    public func updateArticleProgress(id: String, progress: Double) {
        queue.sync {
            let sql = "UPDATE articles SET reading_progress = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_double(stmt, 1, progress)
            bindText(stmt, 2, id)
            sqlite3_step(stmt)
        }
    }

    public func fetchFilterRules() -> [KeywordFilterRule] {
        queue.sync {
            var results: [KeywordFilterRule] = []
            let sql = """
            SELECT id, keyword, target, scope, feed_id, is_case_sensitive, is_enabled, hit_count, created_at
            FROM filter_rules ORDER BY created_at DESC;
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(stmt) == SQLITE_ROW {
                results.append(KeywordFilterRule(
                    id: colText(stmt, 0),
                    keyword: colText(stmt, 1),
                    target: FilterTarget(rawValue: colText(stmt, 2)) ?? .title,
                    scope: FilterScope(rawValue: colText(stmt, 3)) ?? .global,
                    feedId: colOptionalText(stmt, 4),
                    isCaseSensitive: sqlite3_column_int(stmt, 5) != 0,
                    isEnabled: sqlite3_column_int(stmt, 6) != 0,
                    hitCount: Int(sqlite3_column_int(stmt, 7)),
                    createdAt: sqlite3_column_int64(stmt, 8)
                ))
            }
            return results
        }
    }

    public func upsertFilterRule(_ rule: KeywordFilterRule) {
        queue.sync {
            let sql = """
            INSERT OR REPLACE INTO filter_rules
                (id, keyword, target, scope, feed_id, is_case_sensitive, is_enabled, hit_count, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, rule.id)
            bindText(stmt, 2, rule.keyword)
            bindText(stmt, 3, rule.target.rawValue)
            bindText(stmt, 4, rule.scope.rawValue)
            bindOptionalText(stmt, 5, rule.feedId)
            sqlite3_bind_int(stmt, 6, rule.isCaseSensitive ? 1 : 0)
            sqlite3_bind_int(stmt, 7, rule.isEnabled ? 1 : 0)
            sqlite3_bind_int(stmt, 8, Int32(rule.hitCount))
            sqlite3_bind_int64(stmt, 9, rule.createdAt)
            sqlite3_step(stmt)
        }
    }

    public func deleteFilterRule(id: String) {
        queue.sync {
            let sql = "DELETE FROM filter_rules WHERE id = ?;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, id)
            sqlite3_step(stmt)
        }
    }

    public func fetchDailyStats() -> [DailyReadingStat] {
        queue.sync {
            var results: [DailyReadingStat] = []
            let sql = "SELECT date_key, reading_seconds, words_read, articles_read FROM daily_stats ORDER BY date_key ASC;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(stmt) == SQLITE_ROW {
                results.append(DailyReadingStat(
                    dateKey: colText(stmt, 0),
                    readingSeconds: Int(sqlite3_column_int(stmt, 1)),
                    wordsRead: Int(sqlite3_column_int(stmt, 2)),
                    articlesRead: Int(sqlite3_column_int(stmt, 3))
                ))
            }
            return results
        }
    }

    public func incrementDailyStat(dateKey: String, addSeconds: Int, addWords: Int, addArticles: Int, feedId: String? = nil) {
        queue.sync {
            let sql = """
            INSERT INTO daily_stats (date_key, reading_seconds, words_read, articles_read)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(date_key) DO UPDATE SET
                reading_seconds = daily_stats.reading_seconds + excluded.reading_seconds,
                words_read = daily_stats.words_read + excluded.words_read,
                articles_read = daily_stats.articles_read + excluded.articles_read;
            """
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                bindText(stmt, 1, dateKey)
                sqlite3_bind_int(stmt, 2, Int32(addSeconds))
                sqlite3_bind_int(stmt, 3, Int32(addWords))
                sqlite3_bind_int(stmt, 4, Int32(addArticles))
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)

            if let feedId = feedId, !feedId.isEmpty {
                let feedSql = """
                INSERT INTO feed_stats (feed_id, reading_seconds, words_read, articles_read)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(feed_id) DO UPDATE SET
                    reading_seconds = feed_stats.reading_seconds + excluded.reading_seconds,
                    words_read = feed_stats.words_read + excluded.words_read,
                    articles_read = feed_stats.articles_read + excluded.articles_read;
                """
                var fstmt: OpaquePointer?
                if sqlite3_prepare_v2(db, feedSql, -1, &fstmt, nil) == SQLITE_OK {
                    bindText(fstmt, 1, feedId)
                    sqlite3_bind_int(fstmt, 2, Int32(addSeconds))
                    sqlite3_bind_int(fstmt, 3, Int32(addWords))
                    sqlite3_bind_int(fstmt, 4, Int32(addArticles))
                    sqlite3_step(fstmt)
                }
                sqlite3_finalize(fstmt)
            }
        }
    }

    public func mergeDailyStat(_ stat: DailyReadingStat) {
        queue.sync {
            let sql = """
            INSERT INTO daily_stats (date_key, reading_seconds, words_read, articles_read)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(date_key) DO UPDATE SET
                reading_seconds = MAX(daily_stats.reading_seconds, excluded.reading_seconds),
                words_read = MAX(daily_stats.words_read, excluded.words_read),
                articles_read = MAX(daily_stats.articles_read, excluded.articles_read);
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            bindText(stmt, 1, stat.dateKey)
            sqlite3_bind_int(stmt, 2, Int32(stat.readingSeconds))
            sqlite3_bind_int(stmt, 3, Int32(stat.wordsRead))
            sqlite3_bind_int(stmt, 4, Int32(stat.articlesRead))
            sqlite3_step(stmt)
        }
    }

    public func fetchFeedStats() -> [String: (seconds: Int, words: Int, articles: Int)] {
        queue.sync {
            var dict: [String: (Int, Int, Int)] = [:]
            let sql = "SELECT feed_id, reading_seconds, words_read, articles_read FROM feed_stats;"
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [:] }
            while sqlite3_step(stmt) == SQLITE_ROW {
                dict[colText(stmt, 0)] = (
                    Int(sqlite3_column_int(stmt, 1)),
                    Int(sqlite3_column_int(stmt, 2)),
                    Int(sqlite3_column_int(stmt, 3))
                )
            }
            return dict
        }
    }

    public func writeWidgetSnapshot(_ snapshot: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: widgetSnapshotURL, options: .atomic)
        }
    }

    private func colText(_ stmt: OpaquePointer?, _ idx: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, idx) else { return "" }
        return String(cString: c)
    }

    private func colOptionalText(_ stmt: OpaquePointer?, _ idx: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, idx) else { return nil }
        return String(cString: c)
    }

    private func bindText(_ stmt: OpaquePointer?, _ idx: Int32, _ val: String) {
        sqlite3_bind_text(stmt, idx, val, -1, SQLITE_TRANSIENT)
    }

    private func bindOptionalText(_ stmt: OpaquePointer?, _ idx: Int32, _ val: String?) {
        if let v = val {
            sqlite3_bind_text(stmt, idx, v, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, idx)
        }
    }
}
