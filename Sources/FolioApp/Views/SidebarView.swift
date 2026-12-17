import SwiftUI

public struct SidebarView: View {
    @EnvironmentObject var store: FolioStore
    @State private var collapsedFolders: Set<String> = []

    public init() {}

    public var body: some View {
        let p = store.palette
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(p.accent)
                        .frame(width: 28, height: 28)
                    Image(systemName: "book.pages.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Folio 阅笺")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                    Text(store.inoreaderConfig.isEnabled ? "Inoreader · 本地" : "Editorial Sanctuary")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(p.inkMuted)
                }
                Spacer()
                Button(action: { store.showAddFeedSheet = true }) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(p.inkSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(p.elevated))
                }
                .buttonStyle(.plain)
                .help("添加订阅源 (⌘N)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Rectangle().fill(p.hairline).frame(height: 1)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 2) {
                        sidebarSectionTitle("阅读视图", palette: p)
                        sidebarRow(
                            icon: "sun.max",
                            title: "今日阅笺",
                            count: store.unreadCount(for: .today),
                            selected: store.destination == .today,
                            palette: p
                        ) { store.destination = .today }

                        sidebarRow(
                            icon: "circle.inset.filled",
                            title: "全部未读",
                            count: store.unreadCount(for: .allUnread),
                            selected: store.destination == .allUnread,
                            palette: p
                        ) { store.destination = .allUnread }

                        sidebarRow(
                            icon: "star",
                            title: "收藏星标",
                            count: store.articles.filter { $0.isStarred && store.matchingRule(for: $0) == nil }.count,
                            selected: store.destination == .starred,
                            palette: p
                        ) { store.destination = .starred }

                        sidebarRow(
                            icon: "tray.full",
                            title: "全部文章",
                            count: nil,
                            selected: store.destination == .allArticles,
                            palette: p
                        ) { store.destination = .allArticles }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        sidebarSectionTitle("秩序与洞察", palette: p)
                        sidebarRow(
                            icon: "line.3.horizontal.decrease.circle",
                            title: "拦截记录",
                            count: store.mutedArticles.count,
                            selected: store.destination == .filterStudio,
                            accentBadge: false,
                            palette: p
                        ) { store.destination = .filterStudio }

                        sidebarRow(
                            icon: "square.grid.3x3.topleft.filled",
                            title: "阅读统计与热力图",
                            count: nil,
                            selected: store.destination == .readingStats,
                            palette: p
                        ) { store.destination = .readingStats }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            sidebarSectionTitle("订阅源", palette: p)
                            Spacer()
                            if store.isSyncing {
                                ProgressView()
                                    .scaleEffect(0.55)
                                    .frame(width: 14, height: 14)
                                    .padding(.trailing, 12)
                            }
                        }

                        ForEach(store.groupedFolders, id: \.folder) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Button(action: { toggleFolder(group.folder) }) {
                                        Image(systemName: collapsedFolders.contains(group.folder) ? "chevron.right" : "chevron.down")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(p.inkMuted)
                                            .frame(width: 14, height: 14)
                                    }
                                    .buttonStyle(.plain)

                                    Button(action: { store.destination = .folder(group.folder) }) {
                                        HStack {
                                            Text(group.folder)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(store.destination == .folder(group.folder) ? p.accent : p.inkSecondary)
                                            Spacer()
                                            let folderUnread = store.unreadCount(for: .folder(group.folder))
                                            if folderUnread > 0 {
                                                Text("\(folderUnread)")
                                                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                                                    .foregroundColor(p.inkMuted)
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)

                                if !collapsedFolders.contains(group.folder) {
                                    ForEach(group.feeds) { feed in
                                        feedRow(feed, palette: p)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 14)
            }

            Rectangle().fill(p.hairline).frame(height: 1)

            HStack(spacing: 10) {
                Button(action: { store.destination = .readingStats }) {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 11))
                            .foregroundColor(p.accent)
                        Text("今日 \(DateKeyFormatter.formatDuration(store.todayStat.readingSeconds)) · \(DateKeyFormatter.formatWordCount(store.todayStat.wordsRead))")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(p.inkSecondary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: { store.showSettingsSheet = true }) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSecondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("设置、Inoreader 与 WebDAV 同步 (⌘,)")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(p.sidebarBg)
    }

    private func toggleFolder(_ folder: String) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if collapsedFolders.contains(folder) {
                collapsedFolders.remove(folder)
            } else {
                collapsedFolders.insert(folder)
            }
        }
    }

    private func sidebarSectionTitle(_ text: String, palette p: EditorialPalette) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundColor(p.inkMuted)
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
    }

    private func sidebarRow(
        icon: String,
        title: String,
        count: Int?,
        selected: Bool,
        accentBadge: Bool = true,
        palette p: EditorialPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? p.accent : p.inkSecondary)
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? p.inkPrimary : p.inkSecondary)
                    .lineLimit(1)

                Spacer()

                if let count = count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(selected && accentBadge ? p.accent : p.inkMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(selected ? p.accentSoft : p.elevated.opacity(0.8))
                        )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? p.surface : Color.clear)
                    .shadow(color: selected ? Color.black.opacity(p.isDark ? 0.25 : 0.04) : .clear, radius: 2, y: 1)
            )
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func feedRow(_ feed: Feed, palette p: EditorialPalette) -> some View {
        let selected = store.destination == .feed(feed.id)
        let unread = store.unreadCount(for: .feed(feed.id))

        return Button(action: { store.destination = .feed(feed.id) }) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(selected ? p.accentSoft : p.elevated)
                        .frame(width: 18, height: 18)
                    Text(String(feed.title.prefix(1)).uppercased())
                        .font(.system(size: 10, weight: .bold, design: .serif))
                        .foregroundColor(selected ? p.accent : p.inkSecondary)
                }

                Text(feed.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? p.inkPrimary : p.inkSecondary)
                    .lineLimit(1)

                if feed.autoFetchFullText {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 9.5))
                        .foregroundColor(p.accent.opacity(0.85))
                        .help("已开启自动获取全文")
                }

                Spacer()

                if unread > 0 {
                    Text("\(unread)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(selected ? p.accent : p.inkMuted)
                }
            }
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? p.surface : Color.clear)
            )
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(feed.autoFetchFullText ? "关闭自动获取全文" : "开启自动获取全文") {
                store.toggleFeedAutoFullText(feedId: feed.id)
            }
            Button(feed.notifyOnNewArticles ? "关闭更新通知" : "开启更新通知") {
                store.toggleFeedNotify(feedId: feed.id)
            }
            Button("编辑订阅源配置…") {
                store.editingFeed = feed
            }
            Button("管理拦截规则") {
                store.destination = .filterStudio
            }
            Divider()
            Button("退订此订阅源", role: .destructive) {
                store.deleteFeed(id: feed.id)
            }
        }
    }
}
