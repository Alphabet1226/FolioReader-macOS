import Foundation

public enum WebDAVError: LocalizedError {
    case invalidURL
    case httpStatus(Int, String)
    case encodingError

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "WebDAV 服务器地址格式无效"
        case .httpStatus(let code, let msg): return "WebDAV 请求失败 (HTTP \(code))：\(msg)"
        case .encodingError: return "同步数据编码失败"
        }
    }
}

public final class WebDAVSyncService {
    private let session: URLSession

    public init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        self.session = URLSession(configuration: cfg)
    }

    private func authHeader(username: String, password: String) -> String {
        let raw = "\(username):\(password)"
        let encoded = Data(raw.utf8).base64EncodedString()
        return "Basic \(encoded)"
    }

    private func resolveRemoteURL(config: WebDAVConfig) throws -> URL {
        let base = config.serverUrl.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = config.remotePath.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !base.isEmpty, let url = URL(string: "\(base)/\(path)") else {
            throw WebDAVError.invalidURL
        }
        return url
    }

    public func testConnection(config: WebDAVConfig) async throws -> String {
        let base = config.serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: base) else { throw WebDAVError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "PROPFIND"
        req.setValue("0", forHTTPHeaderField: "Depth")
        req.setValue(authHeader(username: config.username, password: config.password), forHTTPHeaderField: "Authorization")

        let (_, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw WebDAVError.invalidURL }
        if (200...299).contains(http.statusCode) || http.statusCode == 207 {
            return "连接成功 (HTTP \(http.statusCode))"
        }
        throw WebDAVError.httpStatus(http.statusCode, HTTPURLResponse.localizedString(forStatusCode: http.statusCode))
    }

    public func downloadPayload(config: WebDAVConfig) async throws -> FolioSyncPayload? {
        let url = try resolveRemoteURL(config: config)
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(authHeader(username: config.username, password: config.password), forHTTPHeaderField: "Authorization")

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw WebDAVError.invalidURL }
        if http.statusCode == 404 {
            return nil // First sync, remote file does not exist yet
        }
        guard (200...299).contains(http.statusCode) else {
            throw WebDAVError.httpStatus(http.statusCode, "下载远程配置失败")
        }
        return try JSONDecoder().decode(FolioSyncPayload.self, from: data)
    }

    public func uploadPayload(_ payload: FolioSyncPayload, config: WebDAVConfig) async throws {
        let remoteURL = try resolveRemoteURL(config: config)
        let parentURL = remoteURL.deletingLastPathComponent()
        var mkcol = URLRequest(url: parentURL)
        mkcol.httpMethod = "MKCOL"
        mkcol.setValue(authHeader(username: config.username, password: config.password), forHTTPHeaderField: "Authorization")
        _ = try? await session.data(for: mkcol)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let body = try? encoder.encode(payload) else {
            throw WebDAVError.encodingError
        }

        var put = URLRequest(url: remoteURL)
        put.httpMethod = "PUT"
        put.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        put.setValue(authHeader(username: config.username, password: config.password), forHTTPHeaderField: "Authorization")
        put.httpBody = body

        let (_, resp) = try await session.data(for: put)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            throw WebDAVError.httpStatus(code, "上传同步文件失败")
        }
    }
}

public enum OPMLCodec {
    public static func export(feeds: [Feed]) -> String {
        let grouped = Dictionary(grouping: feeds, by: { $0.folder })
        var lines: [String] = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<opml version=\"2.0\">",
            "  <head>",
            "    <title>Folio 阅笺 订阅导出</title>",
            "  </head>",
            "  <body>"
        ]
        for folder in grouped.keys.sorted() {
            let escapedFolder = escapeXML(folder)
            lines.append("    <outline text=\"\(escapedFolder)\" title=\"\(escapedFolder)\">")
            for feed in (grouped[folder] ?? []).sorted(by: { $0.title < $1.title }) {
                let t = escapeXML(feed.title)
                let xmlUrl = escapeXML(feed.feedUrl)
                let htmlUrl = escapeXML(feed.siteUrl)
                let fullText = feed.autoFetchFullText ? "true" : "false"
                lines.append("      <outline type=\"rss\" text=\"\(t)\" title=\"\(t)\" xmlUrl=\"\(xmlUrl)\" htmlUrl=\"\(htmlUrl)\" folioAutoFullText=\"\(fullText)\"/>")
            }
            lines.append("    </outline>")
        }
        lines.append("  </body>")
        lines.append("</opml>")
        return lines.joined(separator: "\n")
    }

    public static func parse(data: Data) -> [Feed] {
        let delegate = OPMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.feeds
    }

    private static func escapeXML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

private final class OPMLParserDelegate: NSObject, XMLParserDelegate {
    var feeds: [Feed] = []
    private var folderStack: [String] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        guard elementName.lowercased() == "outline" else { return }
        if let xmlUrl = attributeDict["xmlUrl"] ?? attributeDict["xmlurl"], !xmlUrl.isEmpty {
            let title = attributeDict["title"] ?? attributeDict["text"] ?? xmlUrl
            let siteUrl = attributeDict["htmlUrl"] ?? attributeDict["htmlurl"] ?? ""
            let folder = folderStack.last ?? "导入订阅"
            let autoFull = (attributeDict["folioAutoFullText"] ?? "false").lowercased() == "true"
            feeds.append(Feed(
                id: RSSParser.stableId(feedId: "opml", key: xmlUrl),
                title: title,
                feedUrl: xmlUrl,
                siteUrl: siteUrl,
                folder: folder,
                autoFetchFullText: autoFull
            ))
        } else if let folderName = attributeDict["title"] ?? attributeDict["text"], !folderName.isEmpty {
            folderStack.append(folderName)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName.lowercased() == "outline", !folderStack.isEmpty {
            if folderStack.count > 0 {
                _ = folderStack.popLast()
            }
        }
    }
}
