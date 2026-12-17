import SwiftUI
import AppKit

@main
public struct FolioMacApp: App {
    @StateObject private var store = FolioStore()

    public init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    public var body: some Scene {
        WindowGroup("Folio 阅笺") {
            MainContentView()
                .environmentObject(store)
                .frame(minWidth: 1020, minHeight: 660)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("添加订阅源…") {
                    store.showAddFeedSheet = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("立即同步订阅源") {
                    Task { await store.syncAllFeeds() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("WebDAV 双向同步") {
                    Task { await store.syncWithWebDAV() }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button("设置、Inoreader 与备份…") {
                    store.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("阅读") {
                Button("下一篇文章") { store.selectNextArticle(step: 1) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("上一篇文章") { store.selectNextArticle(step: -1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Divider()
                Button("切换已读/未读") {
                    if let art = store.selectedArticle {
                        store.setRead(articleId: art.id, isRead: !art.isRead)
                    }
                }
                .keyboardShortcut("m", modifiers: [])
                Button("收藏星标") {
                    if let art = store.selectedArticle {
                        store.toggleStar(articleId: art.id)
                    }
                }
                .keyboardShortcut("s", modifiers: [])
                Button("提取/恢复当前文章全文") {
                    if let art = store.selectedArticle {
                        store.toggleFullText(for: art.id)
                    }
                }
                .keyboardShortcut("f", modifiers: [])
                Divider()
                Button("拦截工坊") { store.destination = .filterStudio }
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Button("阅读统计与热力图") { store.destination = .readingStats }
                    .keyboardShortcut("2", modifiers: [.command, .option])
            }
        }
    }
}
