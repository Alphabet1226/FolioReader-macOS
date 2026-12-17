import Foundation

public enum InoreaderError: LocalizedError {
    case missingCredentials(String)
    case authFailed(String)
    case httpError(Int, String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .missingCredentials(let msg): return msg
        case .authFailed(let msg): return "Inoreader 登录失败：\(msg)"
        case .httpError(let code, let body): return "Inoreader API 错误 (\(code))：\(body)"
        case .invalidResponse: return "无法解析 Inoreader 返回数据"
        }
    }
}

public struct InoreaderTokenResponse {
    public let accessToken: String
    public let refreshToken: String
    public let expiresAtMs: Int64
}

public struct InoreaderSyncResult {
    public let feeds: [Feed]
    public let articles: [Article]
    public let updatedConfig: InoreaderConfig
}

public final class InoreaderService {
    private let baseURL = "https://www.inoreader.com"
    private let userAgent = "FolioReader/1.1"
    private let session: URLSession

    public init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        self.session = URLSession(configuration: cfg)
    }

    public func buildAuthorizeURL(config: InoreaderConfig, state: String) throws -> URL {
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appId.isEmpty else {
            throw InoreaderError.missingCredentials("请先填写 App ID")
        }
        let redirect = config.redirectUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "http://localhost:19482/callback"
            : config.redirectUri.trimmingCharacters(in: .whitespacesAndNewlines)
        var comps = URLComponents(string: "\(baseURL)/oauth2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: appId),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "read write"),
            URLQueryItem(name: "state", value: state)
        ]
        guard let url = comps.url else { throw InoreaderError.invalidResponse }
        return url
    }

    public func exchangeOAuthCode(config: InoreaderConfig, code: String) async throws -> InoreaderTokenResponse {
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let appKey = config.appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appId.isEmpty, !appKey.isEmpty else {
            throw InoreaderError.missingCredentials("请先填写 App ID 和 App Key")
        }
        let redirect = config.redirectUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "http://localhost:19482/callback"
            : config.redirectUri.trimmingCharacters(in: .whitespacesAndNewlines)
        var req = URLRequest(url: URL(string: "\(baseURL)/oauth2/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "code", value: code.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "client_id", value: appId),
            URLQueryItem(name: "client_secret", value: appKey),
            URLQueryItem(name: "scope", value: "read write"),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        return try await parseTokenResponse(for: req)
    }

    public func refreshOAuthToken(config: InoreaderConfig) async throws -> InoreaderTokenResponse {
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let appKey = config.appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let refresh = config.refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !appId.isEmpty, !appKey.isEmpty, !refresh.isEmpty else {
            throw InoreaderError.missingCredentials("缺少刷新授权凭据")
        }
        var req = URLRequest(url: URL(string: "\(baseURL)/oauth2/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: appId),
            URLQueryItem(name: "client_secret", value: appKey),
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: refresh)
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        return try await parseTokenResponse(for: req)
    }

    private func parseTokenResponse(for req: URLRequest) async throws -> InoreaderTokenResponse {
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let body = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(status) else {
            throw InoreaderError.authFailed("HTTP \(status): \(body.prefix(140))")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = (json["access_token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !access.isEmpty else {
            throw InoreaderError.invalidResponse
        }
        let refresh = (json["refresh_token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let expiresIn = (json["expires_in"] as? Int64) ?? Int64(json["expires_in"] as? Int ?? 86400)
        return InoreaderTokenResponse(
            accessToken: access,
            refreshToken: refresh,
            expiresAtMs: Int64(Date().timeIntervalSince1970 * 1000) + expiresIn * 1000
        )
    }

    public func authenticateClientLogin(config: InoreaderConfig) async throws -> String {
        let email = config.email.trimmingCharacters(in: .whitespacesAndNewlines)
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let appKey = config.appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !config.password.isEmpty else {
            throw InoreaderError.missingCredentials("请先填写 Inoreader 邮箱和密码")
        }
        guard !appId.isEmpty, !appKey.isEmpty else {
            throw InoreaderError.missingCredentials("Inoreader API 要求必填 App ID 和 App Key（否则接口会返回 HTTP 403）")
        }
        guard let url = URL(string: "\(baseURL)/accounts/ClientLogin") else {
            throw InoreaderError.invalidResponse
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(appId, forHTTPHeaderField: "AppId")
        req.setValue(appKey, forHTTPHeaderField: "AppKey")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "Email", value: email),
            URLQueryItem(name: "Passwd", value: config.password)
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)

        let (data, resp) = try await session.data(for: req)
        let http = resp as? HTTPURLResponse
        let body = String(data: data, encoding: .utf8) ?? ""
        guard let status = http?.statusCode, (200...299).contains(status) else {
            throw InoreaderError.authFailed(body.isEmpty ? "HTTP \(http?.statusCode ?? 0)" : String(body.prefix(120)))
        }
        for line in body.components(separatedBy: .newlines) {
            if line.hasPrefix("Auth=") {
                return String(line.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        throw InoreaderError.authFailed("响应中未找到 Auth Token")
    }

    private func authorizedRequest(url: URL, config: InoreaderConfig, method: String = "GET") throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let appId = config.appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let appKey = config.appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !appId.isEmpty { req.setValue(appId, forHTTPHeaderField: "AppId") }
        if !appKey.isEmpty { req.setValue(appKey, forHTTPHeaderField: "AppKey") }

        switch config.authMode {
        case .webOAuth, .bearerToken:
            let token = config.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { throw InoreaderError.missingCredentials("请先完成网页授权或填写 Token") }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        case .clientLogin:
            let auth = config.clientLoginAuthToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !auth.isEmpty else { throw InoreaderError.missingCredentials("请先填写 Inoreader 登录凭据") }
            req.setValue("GoogleLogin auth=\(auth)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    private func ensureFreshAuth(_ config: InoreaderConfig, forceRefresh: Bool = false) async throws -> InoreaderConfig {
        var active = config
        switch active.authMode {
        case .clientLogin:
            if forceRefresh || active.clientLoginAuthToken.isEmpty {
                active.clientLoginAuthToken = try await authenticateClientLogin(config: active)
            }
        case .webOAuth:
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let expired = active.tokenExpiresAt > 0 && nowMs >= active.tokenExpiresAt - 120_000
            if (forceRefresh || expired || active.accessToken.isEmpty), !active.refreshToken.isEmpty {
                let refreshed = try await refreshOAuthToken(config: active)
                active.accessToken = refreshed.accessToken
                if !refreshed.refreshToken.isEmpty { active.refreshToken = refreshed.refreshToken }
                active.tokenExpiresAt = refreshed.expiresAtMs
            }
        case .bearerToken:
            break
        }
        return active
    }

    public func sync(config: InoreaderConfig, existingFeeds: [Feed], articleLimit: Int = 50) async throws -> InoreaderSyncResult {
        var active = try await ensureFreshAuth(config, forceRefresh: false)
        let feeds: [Feed]
        do {
            feeds = try await fetchSubscriptions(config: active, existingFeeds: existingFeeds)
        } catch InoreaderError.httpError(let code, _) where (code == 401 || (code == 403 && active.authMode == .clientLogin)) {
            if active.authMode == .clientLogin || !active.refreshToken.isEmpty {
                active = try await ensureFreshAuth(active, forceRefresh: true)
                feeds = try await fetchSubscriptions(config: active, existingFeeds: existingFeeds)
            } else {
                throw InoreaderError.httpError(code, "认证无效或缺少 App ID / App Key")
            }
        }
        let articles = try await fetchStreamContents(config: active, feeds: feeds, articleLimit: max(10, min(500, articleLimit)))
        active.lastSyncedAt = Int64(Date().timeIntervalSince1970 * 1000)
        return InoreaderSyncResult(feeds: feeds, articles: articles, updatedConfig: active)
    }

    private func fetchSubscriptions(config: InoreaderConfig, existingFeeds: [Feed]) async throws -> [Feed] {
        guard let url = URL(string: "\(baseURL)/reader/api/0/subscription/list?output=json") else {
            throw InoreaderError.invalidResponse
        }
        let req = try authorizedRequest(url: url, config: config)
        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data, config: config)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let subs = json["subscriptions"] as? [[String: Any]] else {
            throw InoreaderError.invalidResponse
        }

        let existingByStream = Dictionary(uniqueKeysWithValues: existingFeeds.compactMap { f in
            f.inoreaderStreamId.map { ($0, f) }
        })
        let existingByUrl = Dictionary(uniqueKeysWithValues: existingFeeds.map { ($0.feedUrl, $0) })
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        var result: [Feed] = []
        for sub in subs {
            let streamId = (sub["id"] as? String) ?? ""
            let title = HTMLPlainText.decodeEntities((sub["title"] as? String) ?? "Inoreader 订阅")
            let rawUrl = (sub["url"] as? String) ?? streamId.replacingOccurrences(of: "feed/", with: "")
            let htmlUrl = (sub["htmlUrl"] as? String) ?? rawUrl
            let iconUrl = sub["iconUrl"] as? String
            let categories = (sub["categories"] as? [[String: Any]]) ?? []
            let folder = (categories.first?["label"] as? String) ?? "Inoreader"

            let existing = existingByStream[streamId] ?? existingByUrl[rawUrl]
            let feedId = existing?.id ?? RSSParser.stableId(feedId: "inoreader", key: streamId.isEmpty ? rawUrl : streamId)

            result.append(Feed(
                id: feedId,
                title: title,
                feedUrl: rawUrl,
                siteUrl: htmlUrl,
                folder: folder,
                iconUrl: iconUrl ?? existing?.iconUrl,
                feedDescription: existing?.feedDescription ?? "",
                autoFetchFullText: existing?.autoFetchFullText ?? false,
                notifyOnNewArticles: existing?.notifyOnNewArticles ?? false,
                sourceType: .inoreader,
                inoreaderStreamId: streamId,
                lastSyncedAt: nowMs,
                sortOrder: existing?.sortOrder ?? result.count
            ))
        }
        return result
    }

    private func fetchStreamContents(config: InoreaderConfig, feeds: [Feed], articleLimit: Int) async throws -> [Article] {
        let feedByStream = Dictionary(uniqueKeysWithValues: feeds.compactMap { f in
            f.inoreaderStreamId.map { ($0, f) }
        })
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        var parsed: [Article] = []
        var continuation: String? = nil
        var seenContinuations = Set<String>()

        while parsed.count < articleLimit {
            let batch = min(100, articleLimit - parsed.count)
            let contParam = continuation.flatMap { c in
                c.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).map { "&c=\($0)" }
            } ?? ""
            guard let url = URL(string: "\(baseURL)/reader/api/0/stream/contents/user/-/state/com.google/reading-list?output=json&n=\(batch)\(contParam)") else {
                throw InoreaderError.invalidResponse
            }
            let req = try authorizedRequest(url: url, config: config)
            let (data, resp) = try await session.data(for: req)
            try validateHTTP(resp, data: data, config: config)

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["items"] as? [[String: Any]] else {
                throw InoreaderError.invalidResponse
            }
            let nextCont = (json["continuation"] as? String).flatMap { $0.isEmpty ? nil : $0 }

            for item in items {
                let itemId = (item["id"] as? String) ?? UUID().uuidString
                let title = HTMLPlainText.decodeEntities((item["title"] as? String) ?? "无标题")
                let origin = item["origin"] as? [String: Any]
                let originStreamId = (origin?["streamId"] as? String) ?? ""
                guard let feed = feedByStream[originStreamId] ?? feeds.first else { continue }

                let canonical = (item["canonical"] as? [[String: Any]])?.first?["href"] as? String
                let alternate = (item["alternate"] as? [[String: Any]])?.first?["href"] as? String
                let link = canonical ?? alternate ?? ""
                let author = (item["author"] as? String) ?? ""
                var summaryHtml = ((item["summary"] as? [String: Any])?["content"] as? String) ?? ""
                if let enclosures = item["enclosure"] as? [[String: Any]] {
                    for enc in enclosures {
                        let href = (enc["href"] as? String) ?? ""
                        let type = ((enc["type"] as? String) ?? "").lowercased()
                        if href.hasPrefix("http") && (type.hasPrefix("video/") || RSSParser.isVideoFileUrl(href)) && !summaryHtml.contains(href) {
                            summaryHtml += "\n<video src=\"\(href)\" controls></video>"
                        }
                    }
                }
                let publishedSec = (item["published"] as? Int64) ?? Int64(item["published"] as? Int ?? Int(nowMs / 1000))
                let categories = (item["categories"] as? [String]) ?? []
                let isRead = categories.contains(where: { $0.hasSuffix("/state/com.google/read") })
                let isStarred = categories.contains(where: { $0.hasSuffix("/state/com.google/starred") })
                let plainSummary = String(
                    FullTextExtractor.stripDuplicateSummaryPrefix(HTMLPlainText.strip(summaryHtml), title: title).prefix(320)
                )
                let cover = RSSParser.extractFirstImage(from: summaryHtml)
                let wc = WordCounter.count(HTMLPlainText.strip(summaryHtml))

                parsed.append(Article(
                    id: RSSParser.stableId(feedId: feed.id, key: itemId),
                    feedId: feed.id,
                    title: title,
                    link: link,
                    author: author,
                    summary: plainSummary,
                    rawHtml: summaryHtml,
                    fullTextHtml: nil,
                    isFullTextFetched: false,
                    coverImageUrl: cover,
                    publishedAt: publishedSec * 1000,
                    fetchedAt: nowMs,
                    isRead: isRead,
                    isStarred: isStarred,
                    wordCount: wc,
                    readingProgress: isRead ? 1.0 : 0.0,
                    inoreaderItemId: itemId
                ))
                if parsed.count >= articleLimit { break }
            }

            guard let c = nextCont, seenContinuations.insert(c).inserted else { break }
            continuation = c
        }
        return parsed
    }

    public func editTag(config: InoreaderConfig, itemId: String, tag: String, add: Bool) async {
        guard config.isEnabled, !itemId.isEmpty,
              let url = URL(string: "\(baseURL)/reader/api/0/edit-tag") else { return }
        guard var req = try? authorizedRequest(url: url, config: config, method: "POST") else { return }
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: add ? "a" : "r", value: tag),
            URLQueryItem(name: "i", value: itemId)
        ]
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        _ = try? await session.data(for: req)
    }

    private func validateHTTP(_ response: URLResponse, data: Data, config: InoreaderConfig) throws {
        guard let http = response as? HTTPURLResponse else {
            throw InoreaderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let raw = HTMLPlainText.strip(String(data: data, encoding: .utf8) ?? "")
            if http.statusCode == 403 && (config.appId.isEmpty || config.appKey.isEmpty) {
                throw InoreaderError.httpError(403, "缺少 App ID 或 App Key，请在 Inoreader 开发者页获取")
            }
            throw InoreaderError.httpError(http.statusCode, raw.isEmpty ? "拒绝访问" : String(raw.prefix(140)))
        }
    }
}
