import Foundation

public enum EditorialBlockKind: Hashable {
    case heading(level: Int)
    case paragraph
    case blockquote
    case codeBlock
    case listItem
    case image(url: String, caption: String?)
    case video(url: String, posterUrl: String?, isEmbed: Bool, caption: String?)
    case divider
}

public struct EditorialBlock: Identifiable, Hashable {
    public let id: String
    public let kind: EditorialBlockKind
    public let text: String

    public init(index: Int, kind: EditorialBlockKind, text: String) {
        self.id = "blk-\(index)-\(text.prefix(16).hashValue)"
        self.kind = kind
        self.text = text
    }
}

public enum FullTextExtractor {

    public struct ExtractionResult {
        public let cleanHtml: String
        public let wordCount: Int
        public let leadImageUrl: String?
    }

    public static func fetchAndExtract(from urlString: String, articleTitle: String? = nil) async throws -> ExtractionResult {
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")

        let (data, _) = try await URLSession.shared.data(for: request)
        let html = decodeHTMLData(data)
        return extract(html: html, baseURL: url, articleTitle: articleTitle)
    }

    public static func extract(html: String, baseURL: URL?, articleTitle: String? = nil) -> ExtractionResult {
        var working = html
        let removeTags = ["script", "style", "noscript", "svg", "nav", "footer", "header", "aside", "form", "button"]
        for tag in removeTags {
            working = replaceRegex(working, pattern: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>", template: "")
        }
        working = stripNonVideoIframes(working)
        working = replaceRegex(working, pattern: "<!--[\\s\\S]*?-->", template: "")

        let ogImage = extractMetaImage(from: html)

        let candidateHtml: String = {
            if let art = firstMatch(working, pattern: "<article\\b[^>]*>([\\s\\S]*?)</article>"),
               WordCounter.count(HTMLPlainText.strip(art)) > 120 {
                return art
            }
            if let main = firstMatch(working, pattern: "<main\\b[^>]*>([\\s\\S]*?)</main>"),
               WordCounter.count(HTMLPlainText.strip(main)) > 120 {
                return main
            }
            if let body = firstMatch(working, pattern: "<body\\b[^>]*>([\\s\\S]*?)</body>") {
                return bestScoredContainer(in: body)
            }
            return working
        }()

        let resolvedHtml = resolveRelativeImageSources(in: candidateHtml, baseURL: baseURL)

        let rawBlocks = parseHTMLToBlocks(resolvedHtml, baseURL: baseURL, articleTitle: articleTitle)
        let blocks = stripDuplicateLeadingTitle(rawBlocks, articleTitle: articleTitle)
        let reconstructedHtml = blocksToCleanHTML(blocks)
        let plainText = blocks.map(\.text).joined(separator: "\n")
        let wc = WordCounter.count(plainText)
        let leadImg = ogImage ?? blocks.compactMap { block -> String? in
            if case .image(let url, _) = block.kind { return url }
            return nil
        }.first

        return ExtractionResult(
            cleanHtml: reconstructedHtml.isEmpty ? resolvedHtml : reconstructedHtml,
            wordCount: max(wc, WordCounter.count(HTMLPlainText.strip(resolvedHtml))),
            leadImageUrl: leadImg
        )
    }

    public static func parseHTMLToBlocks(_ html: String, baseURL: URL? = nil, articleTitle: String? = nil) -> [EditorialBlock] {
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var cleaned = html
        for tag in ["script", "style", "noscript"] {
            cleaned = replaceRegex(cleaned, pattern: "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>", template: "")
        }
        cleaned = resolveRelativeImageSources(in: cleaned, baseURL: baseURL)

        let pattern = "(?i)<(h1|h2|h3|h4|p|blockquote|pre|li)\\b[^>]*>([\\s\\S]*?)</\\1>|<video\\b[^>]*>[\\s\\S]*?</video>|<video\\b[^>]*/>|<iframe\\b[^>]*>[\\s\\S]*?</iframe>|<iframe\\b[^>]*/>|<hr\\s*/?>|<img\\b[^>]+src=[\"']([^\"']+)[\"'][^>]*>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            let text = HTMLPlainText.strip(cleaned)
            let raw = text.isEmpty ? [] : [EditorialBlock(index: 0, kind: .paragraph, text: text)]
            return stripDuplicateLeadingTitle(raw, articleTitle: articleTitle)
        }

        let nsRange = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
        let matches = regex.matches(in: cleaned, options: [], range: nsRange)

        var blocks: [EditorialBlock] = []
        var idx = 0

        for match in matches {
            guard let fullRange = Range(match.range, in: cleaned) else { continue }
            let rawTag = String(cleaned[fullRange])
            let lowTag = rawTag.lowercased()

            if lowTag.hasPrefix("<video") {
                if let srcRaw = firstMatch(rawTag, pattern: "src=[\"']([^\"']+)[\"']"),
                   let src = resolveMediaUrl(srcRaw, baseURL: baseURL) {
                    let posterRaw = firstMatch(rawTag, pattern: "poster=[\"']([^\"']+)[\"']")
                    let poster = posterRaw.flatMap { resolveMediaUrl($0, baseURL: baseURL) }
                    let cap = firstMatch(rawTag, pattern: "title=[\"']([^\"']+)[\"']")
                    if !blocks.contains(where: { if case .video(let u, _, _, _) = $0.kind { return u == src }; return false }) {
                        blocks.append(EditorialBlock(index: idx, kind: .video(url: src, posterUrl: poster, isEmbed: false, caption: cap), text: cap ?? ""))
                        idx += 1
                    }
                }
                continue
            }

            if lowTag.hasPrefix("<iframe") {
                if let srcRaw = firstMatch(rawTag, pattern: "(?:data-)?src=[\"']([^\"']+)[\"']"),
                   let src = resolveMediaUrl(srcRaw, baseURL: baseURL),
                   isVideoEmbedUrl(src) {
                    let cap = firstMatch(rawTag, pattern: "title=[\"']([^\"']+)[\"']")
                    if !blocks.contains(where: { if case .video(let u, _, _, _) = $0.kind { return u == src }; return false }) {
                        blocks.append(EditorialBlock(index: idx, kind: .video(url: src, posterUrl: nil, isEmbed: true, caption: cap), text: cap ?? ""))
                        idx += 1
                    }
                }
                continue
            }

            if lowTag.hasPrefix("<img") {
                if match.range(at: 3).location != NSNotFound,
                   let imgRange = Range(match.range(at: 3), in: cleaned) {
                    let src = String(cleaned[imgRange])
                    if isValidContentImage(src) {
                        let alt = firstMatch(rawTag, pattern: "alt=[\"']([^\"']+)[\"']")
                        blocks.append(EditorialBlock(index: idx, kind: .image(url: src, caption: alt), text: alt ?? ""))
                        idx += 1
                    }
                }
                continue
            }

            if lowTag.hasPrefix("<hr") {
                blocks.append(EditorialBlock(index: idx, kind: .divider, text: ""))
                idx += 1
                continue
            }

            guard match.range(at: 1).location != NSNotFound,
                  match.range(at: 2).location != NSNotFound,
                  let tagNameRange = Range(match.range(at: 1), in: cleaned),
                  let innerRange = Range(match.range(at: 2), in: cleaned) else { continue }

            let tagName = cleaned[tagNameRange].lowercased()
            let innerHtml = String(cleaned[innerRange])

            if tagName == "p", let embeddedImg = RSSParser.extractFirstImage(from: innerHtml), isValidContentImage(embeddedImg) {
                let alt = firstMatch(innerHtml, pattern: "alt=[\"']([^\"']+)[\"']")
                blocks.append(EditorialBlock(index: idx, kind: .image(url: embeddedImg, caption: alt), text: alt ?? ""))
                idx += 1
            }

            let text: String
            if tagName == "pre" {
                text = HTMLPlainText.decodeEntities(replaceRegex(innerHtml, pattern: "<[^>]+>", template: ""))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                text = HTMLPlainText.strip(innerHtml)
            }

            guard !text.isEmpty else { continue }

            let kind: EditorialBlockKind
            switch tagName {
            case "h1": kind = .heading(level: 1)
            case "h2": kind = .heading(level: 2)
            case "h3", "h4": kind = .heading(level: 3)
            case "blockquote": kind = .blockquote
            case "pre": kind = .codeBlock
            case "li": kind = .listItem
            default: kind = .paragraph
            }

            if blocks.last?.text == text && blocks.last?.kind == kind { continue }
            blocks.append(EditorialBlock(index: idx, kind: kind, text: text))
            idx += 1
        }

        if blocks.isEmpty {
            let normalized = replaceRegex(cleaned, pattern: "(?i)<br\\s*/?>", template: "\n")
            let stripped = HTMLPlainText.decodeEntities(replaceRegex(normalized, pattern: "<[^>]+>", template: ""))
            let parts = stripped.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            for part in parts {
                blocks.append(EditorialBlock(index: idx, kind: .paragraph, text: part))
                idx += 1
            }
        }

        return stripDuplicateLeadingTitle(blocks, articleTitle: articleTitle)
    }

    public static func stripDuplicateSummaryPrefix(_ summary: String, title: String) -> String {
        let s = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, t.count >= 4 else { return s }
        if s.caseInsensitiveCompare(t) == .orderedSame { return "" }
        if s.lowercased().hasPrefix(t.lowercased()) {
            let dropped = String(s.dropFirst(t.count))
            return dropped.trimmingCharacters(in: CharacterSet(charactersIn: " -—–|:：.。!！?？\n\r\t"))
        }
        return s
    }

    private static func stripDuplicateLeadingTitle(_ blocks: [EditorialBlock], articleTitle: String?) -> [EditorialBlock] {
        let titleNorm = normalizeForTitleMatch(articleTitle ?? "")
        guard titleNorm.count >= 3, !blocks.isEmpty else { return blocks }
        var result = blocks
        var textChecked = 0
        var idx = 0
        while idx < result.count && textChecked < 2 {
            let blk = result[idx]
            let candidate: String
            switch blk.kind {
            case .heading, .paragraph:
                candidate = blk.text
            case .image, .video, .divider:
                idx += 1
                continue
            default:
                return result
            }
            textChecked += 1
            if isDuplicateTitle(candidate, titleNorm: titleNorm) {
                result.remove(at: idx)
                continue
            }
            if candidate.count >= 45 { break }
            idx += 1
        }
        return result
    }

    private static func isDuplicateTitle(_ candidate: String, titleNorm: String) -> Bool {
        let candNorm = normalizeForTitleMatch(candidate)
        guard !candNorm.isEmpty else { return false }
        if candNorm == titleNorm { return true }
        if titleNorm.count >= 6, candNorm.hasPrefix(titleNorm), candNorm.count <= titleNorm.count + 24 {
            return true
        }
        if candNorm.count >= 8, titleNorm.hasPrefix(candNorm), candNorm.count >= Int(Double(titleNorm.count) * 0.72) {
            return true
        }
        return false
    }

    private static func normalizeForTitleMatch(_ text: String) -> String {
        let stripped = HTMLPlainText.decodeEntities(text).lowercased()
        var out = ""
        out.reserveCapacity(stripped.count)
        for scalar in stripped.unicodeScalars {
            let v = scalar.value
            if CharacterSet.alphanumerics.contains(scalar) || (0x4E00...0x9FFF).contains(v) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    private static func stripNonVideoIframes(_ html: String) -> String {
        let pattern = "(?i)<iframe\\b[^>]*>[\\s\\S]*?</iframe>|<iframe\\b[^>]*/>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return html }
        var out = html
        let matches = regex.matches(in: out, options: [], range: NSRange(out.startIndex..<out.endIndex, in: out))
        for m in matches.reversed() {
            guard let r = Range(m.range, in: out) else { continue }
            let tag = String(out[r])
            let src = firstMatch(tag, pattern: "(?:data-)?src=[\"']([^\"']+)[\"']") ?? ""
            let norm = src.hasPrefix("//") ? "https:\(src)" : src
            if !isVideoEmbedUrl(norm) {
                out.replaceSubrange(r, with: "")
            }
        }
        return out
    }

    private static func resolveMediaUrl(_ raw: String, baseURL: URL?) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let normalized = t.hasPrefix("//") ? "https:\(t)" : t
        if normalized.hasPrefix("http://") || normalized.hasPrefix("https://") { return normalized }
        return baseURL.flatMap { URL(string: normalized, relativeTo: $0)?.absoluteString }
    }

    private static func isVideoEmbedUrl(_ url: String) -> Bool {
        let low = url.lowercased()
        guard low.hasPrefix("http://") || low.hasPrefix("https://") else { return false }
        let hosts = [
            "youtube.com/embed", "youtube-nocookie.com/embed", "youtu.be",
            "player.bilibili.com", "bilibili.com/blackboard",
            "player.vimeo.com", "vimeo.com/video",
            "v.qq.com/txp/iframe", "dailymotion.com/embed", "player.twitch.tv"
        ]
        return hosts.contains(where: { low.contains($0) }) ||
            ((low.contains("/embed/") || low.contains("player.")) && !low.contains("ads") && !low.contains("doubleclick"))
    }

    private static func blocksToCleanHTML(_ blocks: [EditorialBlock]) -> String {
        blocks.map { block in
            let escaped = block.text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            switch block.kind {
            case .heading(let level):
                return "<h\(level)>\(escaped)</h\(level)>"
            case .paragraph:
                return "<p>\(escaped)</p>"
            case .blockquote:
                return "<blockquote>\(escaped)</blockquote>"
            case .codeBlock:
                return "<pre><code>\(escaped)</code></pre>"
            case .listItem:
                return "<li>\(escaped)</li>"
            case .image(let url, let caption):
                let alt = (caption ?? "").replacingOccurrences(of: "\"", with: "&quot;")
                return "<p><img src=\"\(url)\" alt=\"\(alt)\"/></p>"
            case .video(let url, let posterUrl, let isEmbed, let caption):
                if isEmbed {
                    let titleAttr = (caption ?? "").replacingOccurrences(of: "\"", with: "&quot;")
                    return "<iframe src=\"\(url)\" title=\"\(titleAttr)\"></iframe>"
                } else {
                    let posterAttr = posterUrl.map { " poster=\"\($0)\"" } ?? ""
                    return "<video src=\"\(url)\"\(posterAttr) controls></video>"
                }
            case .divider:
                return "<hr/>"
            }
        }.joined(separator: "\n")
    }

    private static func bestScoredContainer(in body: String) -> String {
        let pattern = "(?i)<(div|section)\\b[^>]*>([\\s\\S]*?)</\\1>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return body }
        let matches = regex.matches(in: body, options: [], range: NSRange(body.startIndex..<body.endIndex, in: body))
        var best = body
        var bestScore = 0.0

        for m in matches.prefix(120) {
            guard let r = Range(m.range(at: 2), in: body) else { continue }
            let fragment = String(body[r])
            let pCount = fragment.components(separatedBy: "<p").count - 1
            if pCount < 2 { continue }
            let textLen = Double(HTMLPlainText.strip(fragment).count)
            let linkCount = Double(max(1, fragment.components(separatedBy: "<a ").count - 1))
            let score = (textLen / (1.0 + linkCount * 0.25)) + Double(pCount * 35)
            if score > bestScore && textLen > 240 {
                bestScore = score
                best = fragment
            }
        }
        return best
    }

    private static func resolveRelativeImageSources(in html: String, baseURL: URL?) -> String {
        guard let baseURL = baseURL else { return html }
        guard let regex = try? NSRegularExpression(pattern: "(<img\\b[^>]+src=[\"'])([^\"']+)([\"'])", options: [.caseInsensitive]) else {
            return html
        }
        var result = html
        let matches = regex.matches(in: result, options: [], range: NSRange(result.startIndex..<result.endIndex, in: result))
        for m in matches.reversed() {
            guard let srcRange = Range(m.range(at: 2), in: result) else { continue }
            let src = String(result[srcRange])
            if src.hasPrefix("http://") || src.hasPrefix("https://") || src.hasPrefix("data:") { continue }
            if let resolved = URL(string: src, relativeTo: baseURL)?.absoluteString {
                result.replaceSubrange(srcRange, with: resolved)
            }
        }
        return result
    }

    private static func extractMetaImage(from html: String) -> String? {
        let patterns = [
            "property=[\"']og:image[\"'][^>]+content=[\"']([^\"']+)[\"']",
            "content=[\"']([^\"']+)[\"'][^>]+property=[\"']og:image[\"']"
        ]
        for p in patterns {
            if let img = firstMatch(html, pattern: p), isValidContentImage(img) {
                return img
            }
        }
        return nil
    }

    private static func isValidContentImage(_ url: String) -> Bool {
        let lower = url.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        let blocked = ["pixel", "tracker", "1x1", "spacer", "gravatar", "doubleclick", "analytics", "badge"]
        return !blocked.contains(where: { lower.contains($0) })
    }

    private static func decodeHTMLData(_ data: Data) -> String {
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        let gb18030 = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let gbk = String(data: data, encoding: String.Encoding(rawValue: gb18030)) { return gbk }
        return String(decoding: data, as: UTF8.self)
    }

    private static func replaceRegex(_ text: String, pattern: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text), withTemplate: template)
    }

    private static func firstMatch(_ text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, options: [], range: nsRange),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}
