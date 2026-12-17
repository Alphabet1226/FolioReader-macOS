import SwiftUI

public struct MainContentView: View {
    @EnvironmentObject var store: FolioStore

    public init() {}

    public var body: some View {
        let p = store.palette

        ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 236)

                Rectangle().fill(p.hairline).frame(width: 1)

                if store.destination == .filterStudio {
                    FilterStudioView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.destination == .readingStats {
                    ReadingStatsView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ArticleListView()
                        .frame(width: 340)

                    Rectangle().fill(p.hairline).frame(width: 1)

                    ArticleReaderView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(p.canvas)
            .preferredColorScheme(store.preferences.followSystemTheme ? nil : (p.isDark ? .dark : .light))

            if let toast = store.statusToast {
                HStack(spacing: 12) {
                    Text(toast)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white)
                    if store.lastUndoRule != nil || store.lastUndoBlockedImage != nil {
                        Button("撤销") {
                            if store.lastUndoRule != nil {
                                store.undoLastFilterRule()
                            } else {
                                store.undoLastBlockedImage()
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: 0xFFD2B8))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(Color(hex: 0x1E1C1A).opacity(0.94))
                        .shadow(color: Color.black.opacity(0.22), radius: 12, y: 4)
                )
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $store.keywordBlockDraft) { draft in
            KeywordBlockSheet(draft: draft)
                .environmentObject(store)
        }
        .sheet(item: $store.imageBlockDraft) { draft in
            ImageBlockSheet(draft: draft)
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showAddFeedSheet) {
            AddFeedSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showSettingsSheet) {
            SettingsAndSyncView()
                .environmentObject(store)
        }
        .sheet(item: $store.editingFeed) { feed in
            EditFeedSheet(feed: feed)
                .environmentObject(store)
        }
        .onOpenURL { url in
            store.handleDeepLink(url)
        }
    }
}
