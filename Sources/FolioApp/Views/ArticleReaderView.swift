import SwiftUI
import AVKit
import WebKit

public struct ArticleReaderView: View {
    @EnvironmentObject var store: FolioStore
    @State private var showTypographyPopover = false

    public init() {}

    public var body: some View {
        let p = store.palette

        if let article = store.selectedArticle {
            let feed = store.feed(for: article.feedId)
            let blocks = FullTextExtractor.parseHTMLToBlocks(
                article.displayHtml,
                baseURL: URL(string: article.link),
                articleTitle: article.title
            ).filter { blk in
                if case .image(let url, _) = blk.kind {
                    return !store.isImageBlocked(url: url, feedId: article.feedId)
                }
                return true
            }

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(p.success)
                            .frame(width: 6, height: 6)
                        Text("本次阅读 \(DateKeyFormatter.formatDuration(store.currentSessionSeconds)) · \(article.wordCount) 字")
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundColor(p.inkMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(p.elevated))

                    Spacer()

                    Button(action: {
                        store.toggleFullText(for: article.id)
                    }) {
                        HStack(spacing: 5) {
                            if store.isFetchingFullText {
                                ProgressView().scaleEffect(0.55).frame(width: 12, height: 12)
                            } else {
                                Image(systemName: article.isFullTextFetched ? "doc.text.fill" : "doc.text.magnifyingglass")
                                    .font(.system(size: 12))
                            }
                            Text(store.isFetchingFullText ? "取消" : (article.isFullTextFetched ? "恢复原文" : "提取全文"))
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundColor((article.isFullTextFetched || store.isFetchingFullText) ? p.accent : p.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill((article.isFullTextFetched || store.isFetchingFullText) ? p.accentSoft : p.elevated))
                    }
                    .buttonStyle(.plain)
                    .help("抓取并提取干净全文 / 再次点击恢复原文 (F)")

                    Button(action: { store.toggleStar(articleId: article.id) }) {
                        Image(systemName: article.isStarred ? "star.fill" : "star")
                            .font(.system(size: 13))
                            .foregroundColor(article.isStarred ? Color(hex: 0xD49A2A) : p.inkSecondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(p.elevated))
                    }
                    .buttonStyle(.plain)
                    .help("收藏星标 (S)")

                    Button(action: { store.setRead(articleId: article.id, isRead: !article.isRead) }) {
                        Image(systemName: article.isRead ? "envelope.open" : "envelope.badge")
                            .font(.system(size: 12.5))
                            .foregroundColor(p.inkSecondary)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(p.elevated))
                    }
                    .buttonStyle(.plain)
                    .help("切换已读/未读 (M)")

                    Button(action: { showTypographyPopover.toggle() }) {
                        Text("Aa")
                            .font(.system(size: 12.5, weight: .semibold, design: .serif))
                            .foregroundColor(p.inkPrimary)
                            .frame(width: 30, height: 28)
                            .background(Capsule().fill(p.elevated))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showTypographyPopover, arrowEdge: .bottom) {
                        TypographyPopoverView()
                            .environmentObject(store)
                    }

                    if let url = URL(string: article.link), !article.link.isEmpty {
                        Link(destination: url) {
                            Image(systemName: "safari")
                                .font(.system(size: 13))
                                .foregroundColor(p.inkSecondary)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(p.elevated))
                        }
                        .help("在默认浏览器中打开原文")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(p.canvas)

                Rectangle().fill(p.hairline).frame(height: 1)

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            Text((feed?.title ?? "订阅源").uppercased())
                                .font(.system(size: 11.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundColor(p.accent)
                            if !article.author.isEmpty {
                                Text("·").foregroundColor(p.inkMuted)
                                Text(article.author)
                                    .font(.system(size: 12))
                                    .foregroundColor(p.inkSecondary)
                            }
                            Text("·").foregroundColor(p.inkMuted)
                            Text(DateKeyFormatter.relativeString(from: article.publishedAt))
                                .font(.system(size: 12))
                                .foregroundColor(p.inkMuted)
                            Spacer()
                            if let f = feed {
                                Button(action: { store.toggleFeedAutoFullText(feedId: f.id) }) {
                                    Text(f.autoFetchFullText ? "自动全文 ✓" : "+自动全文")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(f.autoFetchFullText ? p.success : p.inkMuted)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(p.elevated))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 12)

                        Text(article.title)
                            .font(EditorialTypography.headlineFont(
                                family: store.preferences.fontFamily,
                                size: CGFloat(store.preferences.fontSize + 10),
                                weight: EditorialTypography.unreadWeight(for: store.preferences.fontWeight)
                            ))
                            .foregroundColor(p.inkPrimary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .onLongPressGesture(minimumDuration: 0.35) {
                                store.openKeywordBlocker(
                                    text: article.title,
                                    target: .title,
                                    article: article
                                )
                            }
                            .contextMenu {
                                Button("拦截此标题中的关键词…") {
                                    store.openKeywordBlocker(text: article.title, target: .title, article: article)
                                }
                                Button("复制标题") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(article.title, forType: .string)
                                }
                            }
                            .padding(.bottom, 16)

                        HStack(spacing: 12) {
                            Rectangle().fill(p.accent).frame(width: 36, height: 2)
                            Text("\(article.wordCount) 字 · 预计阅读 \(article.estimatedMinutes) 分钟")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.inkMuted)
                        }
                        .padding(.bottom, 26)

                        if let cover = article.coverImageUrl,
                           !store.isImageBlocked(url: cover, feedId: article.feedId),
                           let url = URL(string: cover),
                           !blocks.contains(where: { if case .image(let u, _) = $0.kind { return u == cover }; return false }) {
                            AsyncImage(url: url) { phase in
                                if case .success(let image) = phase {
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(maxWidth: .infinity)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .onLongPressGesture(minimumDuration: 0.35) {
                                            store.openImageBlocker(url: cover, article: article)
                                        }
                                        .contextMenu {
                                            Button("屏蔽此图片…") {
                                                store.openImageBlocker(url: cover, article: article)
                                            }
                                        }
                                        .padding(.bottom, 24)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: CGFloat(store.preferences.fontSize * 0.95)) {
                            ForEach(blocks) { block in
                                EditorialBlockView(
                                    block: block,
                                    preferences: store.preferences,
                                    palette: p,
                                    onLongPressBody: {
                                        store.recordUserActivity()
                                        store.openKeywordBlocker(
                                            text: block.text,
                                            target: .body,
                                            article: article
                                        )
                                    },
                                    onBlockImage: { imgUrl in
                                        store.openImageBlocker(url: imgUrl, article: article)
                                    }
                                )
                            }
                        }

                        VStack(spacing: 16) {
                            Rectangle().fill(p.hairline).frame(height: 1)
                                .padding(.top, 36)

                            HStack {
                                Button(action: { store.selectNextArticle(step: -1) }) {
                                    Label("上一篇", systemImage: "chevron.left")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(p.inkSecondary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.elevated))
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Button(action: {
                                    store.openKeywordBlocker(text: article.plainBodyText, target: .body, article: article)
                                }) {
                                    Label("拦截正文关键词", systemImage: "hand.raised")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(p.accent)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.accentSoft))
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Button(action: { store.selectNextArticle(step: 1) }) {
                                    Label("下一篇", systemImage: "chevron.right")
                                        .labelStyle(.titleAndIcon)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.accent))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 64)
                    }
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(.horizontal, 40)
                    .padding(.top, 28)
                    .frame(maxWidth: .infinity)
                }
                .background(p.canvas)
                .simultaneousGesture(
                    TapGesture().onEnded { store.recordUserActivity() }
                )
            }
        } else {
            VStack(spacing: 14) {
                Image(systemName: "book.closed")
                    .font(.system(size: 38, weight: .ultraLight))
                    .foregroundColor(p.inkMuted)
                Text("Folio 阅笺")
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .foregroundColor(p.inkPrimary)
                Text("从左侧选择一篇文章开始沉浸阅读 · 按 J / K 切换文章")
                    .font(.system(size: 13))
                    .foregroundColor(p.inkMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(p.canvas)
        }
    }
}

private struct EditorialBlockView: View {
    let block: EditorialBlock
    let preferences: AppPreferences
    let palette: EditorialPalette
    let onLongPressBody: () -> Void
    let onBlockImage: (String) -> Void

    @State private var isHovered = false

    var body: some View {
        let baseSize = CGFloat(preferences.fontSize)
        let extraLineSpacing = CGFloat((preferences.lineHeight - 1.15) * preferences.fontSize)
        let bodyWeight = EditorialTypography.swiftWeight(for: preferences.fontWeight)
        let headWeight = EditorialTypography.unreadWeight(for: preferences.fontWeight)

        Group {
            switch block.kind {
            case .heading(let level):
                let size = level == 1 ? baseSize + 6 : (level == 2 ? baseSize + 3.5 : baseSize + 1.5)
                Text(block.text)
                    .font(EditorialTypography.headlineFont(family: preferences.fontFamily, size: size, weight: headWeight))
                    .foregroundColor(palette.inkPrimary)
                    .lineSpacing(4)
                    .padding(.top, 10)
                    .textSelection(.enabled)
                    .onLongPressGesture(minimumDuration: 0.35) { onLongPressBody() }

            case .paragraph:
                Text(block.text)
                    .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: baseSize, weight: bodyWeight))
                    .foregroundColor(palette.inkPrimary.opacity(0.92))
                    .lineSpacing(extraLineSpacing)
                    .textSelection(.enabled)
                    .padding(.vertical, 2)
                    .padding(.horizontal, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isHovered ? palette.elevated.opacity(0.45) : Color.clear)
                    )
                    .padding(.horizontal, -6)
                    .onHover { isHovered = $0 }
                    .onLongPressGesture(minimumDuration: 0.35) { onLongPressBody() }

            case .blockquote:
                HStack(alignment: .top, spacing: 14) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(palette.accent)
                        .frame(width: 3)
                    Text(block.text)
                        .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: baseSize - 0.5, weight: bodyWeight))
                        .italic()
                        .foregroundColor(palette.inkSecondary)
                        .lineSpacing(extraLineSpacing)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.elevated.opacity(0.55)))
                .onLongPressGesture(minimumDuration: 0.35) { onLongPressBody() }

            case .codeBlock:
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(block.text)
                        .font(.system(size: max(12.5, baseSize - 4), design: .monospaced))
                        .foregroundColor(palette.inkPrimary)
                        .textSelection(.enabled)
                        .padding(14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.elevated))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.hairline, lineWidth: 1))
                .onLongPressGesture(minimumDuration: 0.35) { onLongPressBody() }

            case .listItem:
                HStack(alignment: .top, spacing: 10) {
                    Text("•")
                        .font(.system(size: baseSize, weight: .bold))
                        .foregroundColor(palette.accent)
                    Text(block.text)
                        .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: baseSize, weight: bodyWeight))
                        .foregroundColor(palette.inkPrimary.opacity(0.92))
                        .lineSpacing(extraLineSpacing)
                        .textSelection(.enabled)
                }
                .onLongPressGesture(minimumDuration: 0.35) { onLongPressBody() }

            case .image(let urlStr, let caption):
                if let url = URL(string: urlStr) {
                    VStack(alignment: .center, spacing: 8) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let img):
                                img
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            case .empty:
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(palette.elevated)
                                    .frame(height: 180)
                                    .overlay(ProgressView().scaleEffect(0.75))
                            case .failure:
                                EmptyView()
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.35) { onBlockImage(urlStr) }
                        .contextMenu {
                            Button("屏蔽此图片…") { onBlockImage(urlStr) }
                            Link("在浏览器中查看图片", destination: url)
                        }
                        if let cap = caption, !cap.isEmpty {
                            Text(cap)
                                .font(.system(size: 12))
                                .foregroundColor(palette.inkMuted)
                        }
                    }
                    .padding(.vertical, 6)
                }

            case .video(let urlStr, let posterUrl, let isEmbed, let caption):
                MacEditorialVideoView(
                    urlString: urlStr,
                    posterUrl: posterUrl,
                    isEmbed: isEmbed,
                    caption: caption,
                    palette: palette
                )

            case .divider:
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 1)
                    .padding(.vertical, 12)
            }
        }
        .contextMenu {
            if !block.text.isEmpty {
                Button("拦截此段落中的正文关键词…") {
                    onLongPressBody()
                }
                Button("复制段落") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(block.text, forType: .string)
                }
            }
        }
    }
}

struct TypographyPopoverView: View {
    @EnvironmentObject var store: FolioStore

    var body: some View {
        let p = store.palette
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("外观与排版")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                Spacer()
                Toggle("跟随系统", isOn: Binding(
                    get: { store.preferences.followSystemTheme },
                    set: { val in
                        var prefs = store.preferences
                        prefs.followSystemTheme = val
                        store.savePreferences(prefs)
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11.5))
                .foregroundColor(p.inkSecondary)
            }

            HStack(spacing: 10) {
                ForEach(ReaderThemeMode.allCases, id: \.self) { mode in
                    let sample = EditorialPalette.forMode(mode)
                    let selected = store.preferences.theme == mode
                    Button(action: {
                        var prefs = store.preferences
                        prefs.theme = mode
                        if mode == .obsidianOLED { prefs.followSystemTheme = false }
                        store.savePreferences(prefs)
                    }) {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(sample.canvas)
                                .frame(width: 54, height: 34)
                                .overlay(
                                    Text("文")
                                        .font(.system(size: 14, weight: .semibold, design: .serif))
                                        .foregroundColor(sample.inkPrimary)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(selected ? sample.accent : sample.hairline, lineWidth: selected ? 2 : 1)
                                )
                            Text(mode.displayName)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? p.accent : p.inkSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("正文字体")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(p.inkMuted)
                HStack(spacing: 8) {
                    ForEach(ReaderFontFamily.allCases, id: \.self) { fam in
                        let selected = store.preferences.fontFamily == fam
                        Button(action: {
                            var prefs = store.preferences
                            prefs.fontFamily = fam
                            store.savePreferences(prefs)
                        }) {
                            Text(fam.displayName)
                                .font(EditorialTypography.readerFont(family: fam, size: 12.5, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("字体粗细")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(p.inkMuted)
                HStack(spacing: 6) {
                    ForEach(ReaderFontWeightOption.allCases, id: \.self) { opt in
                        let selected = store.preferences.fontWeight == opt.rawValue
                        Button(action: {
                            var prefs = store.preferences
                            prefs.fontWeight = opt.rawValue
                            store.savePreferences(prefs)
                        }) {
                            Text(opt.label)
                                .font(EditorialTypography.readerFont(
                                    family: store.preferences.fontFamily,
                                    size: 11.5,
                                    weight: EditorialTypography.swiftWeight(for: opt.rawValue)
                                ))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("字号")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(p.inkMuted)
                    Spacer()
                    Text("\(Int(store.preferences.fontSize)) pt")
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundColor(p.inkSecondary)
                }
                Slider(
                    value: Binding(
                        get: { store.preferences.fontSize },
                        set: { val in
                            var prefs = store.preferences
                            prefs.fontSize = val
                            store.savePreferences(prefs)
                        }
                    ),
                    in: 14...24,
                    step: 1
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("行距")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(p.inkMuted)
                    Spacer()
                    Text(String(format: "%.2f", store.preferences.lineHeight))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundColor(p.inkSecondary)
                }
                Slider(
                    value: Binding(
                        get: { store.preferences.lineHeight },
                        set: { val in
                            var prefs = store.preferences
                            prefs.lineHeight = val
                            store.savePreferences(prefs)
                        }
                    ),
                    in: 1.4...2.0,
                    step: 0.05
                )
            }
        }
        .padding(18)
        .frame(width: 280)
        .background(p.surface)
    }
}

private struct MacEditorialVideoView: View {
    let urlString: String
    let posterUrl: String?
    let isEmbed: Bool
    let caption: String?
    let palette: EditorialPalette

    @State private var isPlaying = false
    @State private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: 0x121316))

                if !isPlaying {
                    if let pStr = posterUrl, let pUrl = URL(string: pStr) {
                        AsyncImage(url: pUrl) { phase in
                            if case .success(let img) = phase {
                                img.resizable().aspectRatio(contentMode: .fill)
                            }
                        }
                        Color.black.opacity(0.35)
                    }

                    Button(action: {
                        if !isEmbed, let u = URL(string: urlString) {
                            player = AVPlayer(url: u)
                            player?.play()
                        }
                        isPlaying = true
                    }) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .frame(width: 56, height: 56)
                            .background(Circle().fill(Color.black.opacity(0.65)))
                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    VStack {
                        Spacer()
                        HStack {
                            Text(isEmbed ? "嵌入视频" : "视频")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.black.opacity(0.6)))
                            Spacer()
                            if let u = URL(string: urlString) {
                                Link(destination: u) {
                                    Image(systemName: "safari")
                                        .font(.system(size: 12))
                                        .foregroundColor(.white)
                                        .frame(width: 28, height: 28)
                                        .background(Circle().fill(Color.black.opacity(0.6)))
                                }
                            }
                        }
                        .padding(10)
                    }
                } else if !isEmbed, let av = player {
                    VideoPlayer(player: av)
                } else if let u = URL(string: urlString) {
                    MacEmbedWebView(url: u)
                }
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.hairline, lineWidth: 1))

            if let cap = caption, !cap.isEmpty {
                Text(cap)
                    .font(.system(size: 12))
                    .foregroundColor(palette.inkMuted)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct MacEmbedWebView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
