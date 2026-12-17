import Foundation
import CryptoKit

public struct ParsedFeedResult {
    public var title: String
    public var siteUrl: String
    public var description: String
    public var articles: [Article]
}

public final class RSSParser: NSObject, XMLParserDelegate {
    private var feedId: String = ""
    private var feedTitle: String = ""
    private var feedSiteUrl: String = ""
    private var feedDesc: String = ""
    private var articles: [Article] = []

    private var isInsideEntry = false
    private var currentElement = ""
    private var currentText = ""

    private var entryTitle = ""
    private var entryLink = ""
    private var entryGuid = ""
    private var entryAuthor = ""
    private var entrySummary = ""
    private var entryContent = ""
    private var entryPubDate = ""
    private var entryCoverImage: String?
    private var entryVideoUrl: String?

    public static func parse(data: Data, feedId: String, fallbackTitle: String, feedUrl: String, limit: Int = 50) -> ParsedFeedResult {
        if let firstByte = data.first(where: { !$0.isWhitespaceByte }), firstByte == UInt8(ascii: "{") {
            if let jsonResult = parseJSONFeed(data: data, feedId: feedId, fallbackTitle: fallbackTitle, limit: limit) {
                return jsonResult
            }
        }

        let parserDelegate = RSSParser()
        parserDelegate.feedId = feedId
        parserDelegate.feedTitle = fallbackTitle
        let xml = XMLParser(data: data)
        xml.delegate = parserDelegate
        xml.shouldProcessNamespaces = false
        xml.parse()

        let capped = Array(parserDelegate.articles.sorted(by: { $0.publishedAt > $1.publishedAt }).prefix(limit))
        return ParsedFeedResult(
            title: parserDelegate.feedTitle.isEmpty ? fallbackTitle : parserDelegate.feedTitle,
            siteUrl: parserDelegate.feedSiteUrl.isEmpty ? feedUrl : parserDelegate.feedSiteUrl,
            description: parserDelegate.feedDesc,
            articles: capped
        )
    }

    private static func parseJSONFeed(data: Data, feedId: String, fallbackTitle: String, limit: Int) -> ParsedFeedResult? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = obj["items"] as? [[String: Any]] else { return nil }

        let title = (obj["title"] as? String) ?? fallbackTitle
        let siteUrl = (obj["home_page_url"] as? String) ?? ""
        let desc = (obj["description"] as? String) ?? ""
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        var parsed: [Article] = []
        for item in items {
            let itemTitle = HTMLPlainText.decodeEntities((item["title"] as? String) ?? "无标题")
            let link = (item["url"] as? String) ?? (item["external_url"] as? String) ?? ""
            let rawId = (item["id"] as? String) ?? link
            let id = stableId(feedId: feedId, key: rawId.isEmpty ? itemTitle : rawId)
            var html = (item["content_html"] as? String) ?? (item["content_text"] as? String) ?? ""
            if let attachments = item["attachments"] as? [[String: Any]] {
                for att in attachments {
                    let aUrl = (att["url"] as? String) ?? ""
                    let mime = ((att["mime_type"] as? String) ?? "").lowercased()
                    if aUrl.hasPrefix("http") && (mime.hasPrefix("video/") || isVideoFileUrl(aUrl)) && !html.contains(aUrl) {
                        html += "\n<video src=\"\(aUrl)\" controls></video>"
                    }
                }
            }
            let summaryRaw = (item["summary"] as? String) ?? HTMLPlainText.strip(html)
            let summary = String(FullTextExtractor.stripDuplicateSummaryPrefix(summaryRaw, title: itemTitle).prefix(320))
            let authorName: String = {
                if let author = item["author"] as? [String: Any], let n = author["name"] as? String { return n }
                if let authors = item["authors"] as? [[String: Any]], let n = authors.first?["name"] as? String { return n }
                return ""
            }()
            let dateStr = (item["date_published"] as? String) ?? (item["date_modified"] as? String) ?? ""
            let pubMs = parseDateMs(dateStr) ?? nowMs
            let cover = (item["image"] as? String) ?? (item["banner_image"] as? String) ?? extractFirstImage(from: html)
            let wc = WordCounter.count(HTMLPlainText.strip(html.isEmpty ? summary : html))

            parsed.append(Article(
                id: id,
                feedId: feedId,
                title: itemTitle,
                link: link,
                author: authorName,
                summary: summary,
                rawHtml: html,
                fullTextHtml: nil,
                isFullTextFetched: false,
                coverImageUrl: cover,
                publishedAt: pubMs,
                fetchedAt: nowMs,
                isRead: false,
                isStarred: false,
                wordCount: wc,
                readingProgress: 0,
                inoreaderItemId: nil
            ))
        }
        return ParsedFeedResult(title: title, siteUrl: siteUrl, description: desc, articles: Array(parsed.sorted(by: { $0.publishedAt > $1.publishedAt }).prefix(limit)))
    }

    public func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        currentElement = name
        currentText = ""

        if name == "item" || name == "entry" {
            isInsideEntry = true
            entryTitle = ""
            entryLink = ""
            entryGuid = ""
            entryAuthor = ""
            entrySummary = ""
            entryContent = ""
            entryPubDate = ""
            entryCoverImage = nil
            entryVideoUrl = nil
            return
        }

        if isInsideEntry {
            if name == "link", let href = attributeDict["href"], !href.isEmpty {
                let rel = attributeDict["rel"] ?? "alternate"
                if rel == "alternate" || entryLink.isEmpty {
                    entryLink = href
                }
            } else if (name == "enclosure" || name == "media:content" || name == "media:thumbnail"),
                      let url = attributeDict["url"], !url.isEmpty {
                let type = (attributeDict["type"] ?? "").lowercased()
                if type.hasPrefix("video/") || Self.isVideoFileUrl(url) {
                    if entryVideoUrl == nil { entryVideoUrl = url }
                } else if type.isEmpty || type.hasPrefix("image/") || name == "media:thumbnail" {
                    if entryCoverImage == nil { entryCoverImage = url }
                }
            }
        } else {
            if name == "link", let href = attributeDict["href"], !href.isEmpty, feedSiteUrl.isEmpty {
                let rel = attributeDict["rel"] ?? "alternate"
                if rel == "alternate" { feedSiteUrl = href }
            }
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    public func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let str = String(data: CDATABlock, encoding: .utf8) {
            currentText += str
        }
    }

    public func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.lowercased()
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if isInsideEntry {
            switch name {
            case "title":
                if entryTitle.isEmpty { entryTitle = HTMLPlainText.strip(trimmed) }
            case "link":
                if entryLink.isEmpty && !trimmed.isEmpty { entryLink = trimmed }
            case "guid", "id":
                if entryGuid.isEmpty { entryGuid = trimmed }
            case "author", "dc:creator", "name":
                if entryAuthor.isEmpty && !trimmed.isEmpty { entryAuthor = trimmed }
            case "description", "summary":
                if entrySummary.isEmpty { entrySummary = trimmed }
            case "content:encoded", "content":
                if trimmed.count > entryContent.count { entryContent = trimmed }
            case "pubdate", "published", "updated", "dc:date":
                if entryPubDate.isEmpty { entryPubDate = trimmed }
            case "item", "entry":
                finalizeEntry()
                isInsideEntry = false
            default:
                break
            }
        } else {
            switch name {
            case "title":
                if !trimmed.isEmpty && (feedTitle.isEmpty || feedTitle == "新订阅源") {
                    feedTitle = HTMLPlainText.strip(trimmed)
                }
            case "link":
                if feedSiteUrl.isEmpty && !trimmed.isEmpty { feedSiteUrl = trimmed }
            case "description", "subtitle":
                if feedDesc.isEmpty { feedDesc = HTMLPlainText.strip(trimmed) }
            default:
                break
            }
        }
    }

    private func finalizeEntry() {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let title = entryTitle.isEmpty ? "无标题文章" : entryTitle
        var bestHtml = entryContent.count >= entrySummary.count ? entryContent : entrySummary
        if let vUrl = entryVideoUrl, !bestHtml.contains(vUrl) {
            let posterAttr = entryCoverImage.map { " poster=\"\($0)\"" } ?? ""
            bestHtml += "\n<video src=\"\(vUrl)\"\(posterAttr) controls></video>"
        }
        let plainSummary = String(
            FullTextExtractor.stripDuplicateSummaryPrefix(
                HTMLPlainText.strip(entrySummary.isEmpty ? bestHtml : entrySummary),
                title: title
            ).prefix(320)
        )
        let cover = entryCoverImage ?? Self.extractFirstImage(from: bestHtml)
        let pubMs = Self.parseDateMs(entryPubDate) ?? nowMs
        let key = !entryGuid.isEmpty ? entryGuid : (!entryLink.isEmpty ? entryLink : "\(title)-\(pubMs)")
        let id = Self.stableId(feedId: feedId, key: key)
        let wc = WordCounter.count(HTMLPlainText.strip(bestHtml.isEmpty ? plainSummary : bestHtml))

        articles.append(Article(
            id: id,
            feedId: feedId,
            title: title,
            link: entryLink,
            author: entryAuthor,
            summary: plainSummary,
            rawHtml: bestHtml,
            fullTextHtml: nil,
            isFullTextFetched: false,
            coverImageUrl: cover,
            publishedAt: pubMs,
            fetchedAt: nowMs,
            isRead: false,
            isStarred: false,
            wordCount: wc,
            readingProgress: 0,
            inoreaderItemId: nil
        ))
    }

    public static func isVideoFileUrl(_ url: String) -> Bool {
        let clean = (url.components(separatedBy: "?").first ?? url).components(separatedBy: "#").first?.lowercased() ?? ""
        return clean.hasSuffix(".mp4") || clean.hasSuffix(".m4v") || clean.hasSuffix(".webm") ||
            clean.hasSuffix(".mov") || clean.hasSuffix(".m3u8")
    }

    public static func stableId(feedId: String, key: String) -> String {
        let digest = SHA256.hash(data: Data("\(feedId)|\(key)".utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    public static func extractFirstImage(from html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "<img[^>]+src=[\"']([^\"']+)[\"']", options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let srcRange = Range(match.range(at: 1), in: html) else { return nil }
        let url = String(html[srcRange])
        if url.hasPrefix("http://") || url.hasPrefix("https://") {
            return url
        }
        return nil
    }

    public static func parseDateMs(_ raw: String) -> Int64? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }

        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "dd MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd"
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for f in formats {
            df.dateFormat = f
            if let d = df.date(from: s) {
                return Int64(d.timeIntervalSince1970 * 1000)
            }
        }
        return nil
    }
}

private extension UInt8 {
    var isWhitespaceByte: Bool {
        self == 0x20 || self == 0x0A || self == 0x0D || self == 0x09
    }
}
