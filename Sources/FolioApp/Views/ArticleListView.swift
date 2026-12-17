import SwiftUI

public struct ArticleListView: View {
    @EnvironmentObject var store: FolioStore
    @State private var showTypographyPopover = false

    public init() {}

    public var body: some View {
        let p = store.palette
        let list = store.visibleArticles

        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(headerTitle)
                        .font(.system(size: 15.5, weight: .semibold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                        .lineLimit(1)
                    if !list.isEmpty {
                        Text("\(list.count)")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundColor(p.inkMuted)
                    }
                }

                Spacer()

                if case .feed(let fid) = store.destination, let feed = store.feed(for: fid) {
                    Button(action: { store.toggleFeedAutoFullText(feedId: fid) }) {
                        Image(systemName: feed.autoFetchFullText ? "doc.text.fill" : "doc.text")
                            .font(.system(size: 11.5))
                            .foregroundColor(feed.autoFetchFullText ? p.accent : p.inkSecondary)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(feed.autoFetchFullText ? p.accentSoft : p.elevated))
                    }
                    .buttonStyle(.plain)
                    .help("自动获取全文")
                }

                Button(action: { store.showUnreadOnly.toggle() }) {
                    Text("未读")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(store.showUnreadOnly ? .white : p.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(store.showUnreadOnly ? p.accent : p.elevated))
                }
                .buttonStyle(.plain)

                Button(action: { showTypographyPopover.toggle() }) {
                    Text("Aa")
                        .font(EditorialTypography.readerFont(family: store.preferences.fontFamily, size: 11.5, weight: .semibold))
                        .foregroundColor(p.inkPrimary)
                        .frame(width: 28, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.elevated))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showTypographyPopover, arrowEdge: .bottom) {
                    TypographyPopoverView()
                        .environmentObject(store)
                }

                Menu {
                    ForEach(ArticleDensity.allCases, id: \.self) { density in
                        Button(action: {
                            var prefs = store.preferences
                            prefs.articleDensity = density
                            store.savePreferences(prefs)
                        }) {
                            HStack {
                                Text(density.displayName)
                                if store.preferences.articleDensity == density {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "rectangle.grid.1x2")
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSecondary)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.elevated))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 26)

                Button(action: { Task { await store.syncAllFeeds() } }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(p.inkSecondary)
                        .rotationEffect(.degrees(store.isSyncing ? 360 : 0))
                        .animation(store.isSyncing ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: store.isSyncing)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(p.elevated))
                }
                .buttonStyle(.plain)
                .help("同步 (⌘R)")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(p.canvas)

            Rectangle().fill(p.hairline).frame(height: 1)

            if list.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "book")
                        .font(.system(size: 26, weight: .light))
                        .foregroundColor(p.inkMuted)
                    Text(store.feeds.isEmpty ? "暂无订阅源" : "暂无文章")
                        .font(.system(size: 14.5, weight: .semibold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                    if store.feeds.isEmpty {
                        HStack(spacing: 8) {
                            Button("连接 Inoreader") { store.showSettingsSheet = true }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(p.accent))
                            Button("添加订阅") { store.showAddFeedSheet = true }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(p.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(p.elevated))
                        }
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(p.canvas)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 0) {
                        ForEach(list) { article in
                            ArticleStreamRow(
                                article: article,
                                feedTitle: store.feed(for: article.feedId)?.title ?? "订阅源",
                                isSelected: store.selectedArticleId == article.id,
                                preferences: store.preferences,
                                showCover: !store.isImageBlocked(url: article.coverImageUrl, feedId: article.feedId),
                                palette: p,
                                onSelect: { store.selectArticle(article) },
                                onLongPressTitle: {
                                    store.openKeywordBlocker(text: article.title, target: .title, article: article)
                                },
                                onToggleStar: { store.toggleStar(articleId: article.id) },
                                onToggleRead: { store.setRead(articleId: article.id, isRead: !article.isRead) }
                            )
                            Rectangle()
                                .fill(p.hairline.opacity(0.65))
                                .frame(height: 1)
                                .padding(.horizontal, 12)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .background(p.canvas)
            }
        }
    }

    private var headerTitle: String {
        switch store.destination {
        case .today: return "阅笺"
        case .allUnread: return "未读"
        case .starred: return "星标"
        case .allArticles: return "全部"
        case .folder(let name): return name
        case .feed(let fid): return store.feed(for: fid)?.title ?? "订阅"
        case .filterStudio: return "拦截"
        case .readingStats: return "统计"
        }
    }
}

private struct ArticleStreamRow: View {
    let article: Article
    let feedTitle: String
    let isSelected: Bool
    let preferences: AppPreferences
    let showCover: Bool
    let palette: EditorialPalette
    let onSelect: () -> Void
    let onLongPressTitle: () -> Void
    let onToggleStar: () -> Void
    let onToggleRead: () -> Void

    @State private var isHovering = false

    var body: some View {
        let density = preferences.articleDensity
        let titleWeight = article.isRead
            ? EditorialTypography.swiftWeight(for: preferences.fontWeight)
            : EditorialTypography.unreadWeight(for: preferences.fontWeight)
        let bodyWeight = EditorialTypography.swiftWeight(for: preferences.fontWeight)
        let baseTitleSize = CGFloat(max(12.5, min(21.0, preferences.fontSize - 3.5)))
        let minimalSize = CGFloat(max(12.0, min(19.0, preferences.fontSize - 4.5)))

        Group {
            if density == .minimal {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top, spacing: 6) {
                        if !article.isRead {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 5.5, height: 5.5)
                                .padding(.top, 5.5)
                        }
                        Text(article.title)
                            .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: minimalSize, weight: titleWeight))
                            .foregroundColor(article.isRead ? palette.inkSecondary : palette.inkPrimary)
                            .lineSpacing(2)
                            .lineLimit(2)
                            .onLongPressGesture(minimumDuration: 0.35) { onLongPressTitle() }
                    }
                    HStack(spacing: 5) {
                        Text(feedTitle)
                            .font(.system(size: 10.5))
                            .foregroundColor(palette.inkMuted)
                            .lineLimit(1)
                        Text("·").foregroundColor(palette.inkMuted)
                        Text(DateKeyFormatter.relativeString(from: article.publishedAt))
                            .font(.system(size: 10.5))
                            .foregroundColor(palette.inkMuted)
                        Spacer()
                        if article.isStarred {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9.5))
                                .foregroundColor(Color(hex: 0xD49A2A))
                        }
                    }
                    .padding(.leading, article.isRead ? 0 : 11.5)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if !article.isRead {
                            Circle().fill(palette.accent).frame(width: 6, height: 6)
                        }
                        Text(feedTitle)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(article.isRead ? palette.inkMuted : palette.inkSecondary)
                            .lineLimit(1)
                        Text("·").foregroundColor(palette.inkMuted)
                        Text(DateKeyFormatter.relativeString(from: article.publishedAt))
                            .font(.system(size: 11))
                            .foregroundColor(palette.inkMuted)
                        Spacer()
                        if article.isFullTextFetched {
                            Image(systemName: "doc.plaintext")
                                .font(.system(size: 10))
                                .foregroundColor(palette.accent.opacity(0.8))
                        }
                        if article.isStarred {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(Color(hex: 0xD49A2A))
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(article.title)
                                .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: baseTitleSize, weight: titleWeight))
                                .foregroundColor(article.isRead ? palette.inkSecondary : palette.inkPrimary)
                                .lineSpacing(3)
                                .lineLimit(density == .editorial ? 3 : 2)
                                .onLongPressGesture(minimumDuration: 0.35) { onLongPressTitle() }

                            if !article.summary.isEmpty {
                                Text(article.summary)
                                    .font(EditorialTypography.readerFont(family: preferences.fontFamily, size: max(11.0, baseTitleSize - 2.5), weight: bodyWeight))
                                    .foregroundColor(palette.inkMuted)
                                    .lineSpacing(2)
                                    .lineLimit(density == .editorial ? 2 : 1)
                            }
                        }

                        Spacer(minLength: 0)

                        if density == .editorial, showCover, let cover = article.coverImageUrl, let url = URL(string: cover) {
                            AsyncImage(url: url) { phase in
                                if case .success(let image) = phase {
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 62, height: 62)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? palette.surface : (isHovering ? palette.elevated.opacity(0.6) : Color.clear))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(isSelected ? palette.hairline : Color.clear, lineWidth: 1)
                )
        )
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("拦截标题关键词…") { onLongPressTitle() }
            Divider()
            Button(article.isRead ? "标为未读" : "标为已读") { onToggleRead() }
            Button(article.isStarred ? "取消收藏" : "收藏星标") { onToggleStar() }
            if let url = URL(string: article.link), !article.link.isEmpty {
                Divider()
                Link("在浏览器中打开", destination: url)
            }
        }
    }
}
