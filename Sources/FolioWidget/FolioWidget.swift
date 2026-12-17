import WidgetKit
import SwiftUI

// MARK: - Shared Widget Data Models

struct WArticleItem: Codable, Identifiable {
    let id: String
    let title: String
    let feedTitle: String
    let publishedAt: Int64
    let estimatedMinutes: Int
    let isStarred: Bool
}

struct WDailyStat: Codable {
    let dateKey: String
    let readingSeconds: Int
    let wordsRead: Int
    let articlesRead: Int
}

struct WSnapshot: Codable {
    let updatedAt: Int64
    let unreadCount: Int
    let todayReadingSeconds: Int
    let todayWordsRead: Int
    let totalReadingSeconds: Int
    let totalWordsRead: Int
    let currentStreakDays: Int
    let topArticles: [WArticleItem]
    let dailyStats: [WDailyStat]

    static func load() -> WSnapshot {
        let fm = FileManager.default
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let url = appSupport.appendingPathComponent("FolioReader/widget-snapshot.json")
            if let data = try? Data(contentsOf: url),
               let snap = try? JSONDecoder().decode(WSnapshot.self, from: data) {
                return snap
            }
        }
        return WSnapshot(
            updatedAt: Int64(Date().timeIntervalSince1970 * 1000),
            unreadCount: 3,
            todayReadingSeconds: 1260,
            todayWordsRead: 6400,
            totalReadingSeconds: 18420,
            totalWordsRead: 84200,
            currentStreakDays: 7,
            topArticles: [
                WArticleItem(id: "welcome-folio-manifesto", title: "欢迎来到 Folio 阅笺：重新找回平静而专注的深度阅读", feedTitle: "少数派", publishedAt: Int64(Date().timeIntervalSince1970 * 1000), estimatedMinutes: 3, isStarred: true),
                WArticleItem(id: "welcome-typography-craft", title: "The Quiet Craft of Digital Typography", feedTitle: "Daring Fireball", publishedAt: Int64(Date().timeIntervalSince1970 * 1000), estimatedMinutes: 4, isStarred: false)
            ],
            dailyStats: []
        )
    }
}

struct FolioTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WSnapshot
}

struct FolioProvider: TimelineProvider {
    func placeholder(in context: Context) -> FolioTimelineEntry {
        FolioTimelineEntry(date: .now, snapshot: .load())
    }

    func getSnapshot(in context: Context, completion: @escaping (FolioTimelineEntry) -> Void) {
        completion(FolioTimelineEntry(date: .now, snapshot: .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FolioTimelineEntry>) -> Void) {
        let entry = FolioTimelineEntry(date: .now, snapshot: .load())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

// MARK: - Widget 1: Today's Editorial Briefing

struct TodayBriefingWidgetView: View {
    let entry: FolioTimelineEntry
    @Environment(\.widgetFamily) var family

    private let paperBg = Color(red: 0.98, green: 0.973, blue: 0.957)
    private let inkPrimary = Color(red: 0.094, green: 0.090, blue: 0.082)
    private let inkMuted = Color(red: 0.56, green: 0.53, blue: 0.49)
    private let accent = Color(red: 0.722, green: 0.314, blue: 0.173)

    var body: some View {
        let maxRows = family == .systemLarge ? 5 : 3
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "book.pages.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(accent)
                    Text("Folio 今日阅笺")
                        .font(.system(size: 12.5, weight: .bold, design: .serif))
                        .foregroundColor(inkPrimary)
                }
                Spacer()
                Text("\(entry.snapshot.unreadCount) 未读")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(accent.opacity(0.12)))
            }

            Divider().opacity(0.4)

            if entry.snapshot.topArticles.isEmpty {
                Spacer()
                Text("今日订阅已全部阅毕")
                    .font(.system(size: 13, design: .serif))
                    .foregroundColor(inkMuted)
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(entry.snapshot.topArticles.prefix(maxRows)) { item in
                        Link(destination: URL(string: "folio://article/\(item.id)")!) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 12.5, weight: .semibold, design: .serif))
                                    .foregroundColor(inkPrimary)
                                    .lineLimit(1)
                                HStack(spacing: 5) {
                                    Text(item.feedTitle)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(accent)
                                    Text("· 约 \(item.estimatedMinutes) 分钟")
                                        .font(.system(size: 10))
                                        .foregroundColor(inkMuted)
                                }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .containerBackground(paperBg, for: .widget)
    }
}

struct TodayBriefingWidget: Widget {
    let kind = "FolioTodayBriefingWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FolioProvider()) { entry in
            TodayBriefingWidgetView(entry: entry)
        }
        .configurationDisplayName("Folio 今日阅笺")
        .description("在桌面一览最新未读精选文章，点击直达沉浸阅读。")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Widget 2: GitHub-Style Reading Heatmap & Word Count Widget

struct ReadingHeatmapWidgetView: View {
    let entry: FolioTimelineEntry
    @Environment(\.widgetFamily) var family

    private let paperBg = Color(red: 0.98, green: 0.973, blue: 0.957)
    private let inkPrimary = Color(red: 0.094, green: 0.090, blue: 0.082)
    private let inkMuted = Color(red: 0.56, green: 0.53, blue: 0.49)
    private let accent = Color(red: 0.722, green: 0.314, blue: 0.173)
    private let levels: [Color] = [
        Color(red: 0.925, green: 0.910, blue: 0.875),
        Color(red: 0.812, green: 0.918, blue: 0.847),
        Color(red: 0.498, green: 0.788, blue: 0.608),
        Color(red: 0.227, green: 0.604, blue: 0.396),
        Color(red: 0.106, green: 0.431, blue: 0.263)
    ]

    var body: some View {
        let weeks = family == .systemSmall ? 9 : 16
        let statsMap = Dictionary(uniqueKeysWithValues: entry.snapshot.dailyStats.map { ($0.dateKey, $0.readingSeconds) })

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 11))
                        .foregroundColor(accent)
                    Text("连续 \(entry.snapshot.currentStreakDays) 天")
                        .font(.system(size: 12, weight: .bold, design: .serif))
                        .foregroundColor(inkPrimary)
                }
                Spacer()
                Text(formatWords(entry.snapshot.totalWordsRead))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(inkMuted)
            }

            // Mini GitHub Heatmap Tiles
            HStack(spacing: 3) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let daysAgo = (weeks - 1 - w) * 7 + (6 - d)
                            let secs = secondsForDaysAgo(daysAgo, map: statsMap)
                            RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                                .fill(colorFor(seconds: secs))
                                .frame(width: family == .systemSmall ? 10 : 12, height: family == .systemSmall ? 10 : 12)
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            HStack {
                Text("今日 \(entry.snapshot.todayReadingSeconds / 60) 分钟 · \(formatWords(entry.snapshot.todayWordsRead))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundColor(inkMuted)
                Spacer()
            }
        }
        .padding(14)
        .widgetURL(URL(string: "folio://stats")!)
        .containerBackground(paperBg, for: .widget)
    }

    private func secondsForDaysAgo(_ offset: Int, map: [String: Int]) -> Int {
        guard let d = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) else { return 0 }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return map[df.string(from: d)] ?? 0
    }

    private func colorFor(seconds: Int) -> Color {
        if seconds <= 0 { return levels[0] }
        if seconds < 300 { return levels[1] }
        if seconds < 900 { return levels[2] }
        if seconds < 2400 { return levels[3] }
        return levels[4]
    }

    private func formatWords(_ w: Int) -> String {
        w >= 10000 ? String(format: "%.1f万字", Double(w) / 10000.0) : "\(w)字"
    }
}

struct ReadingHeatmapWidget: Widget {
    let kind = "FolioReadingHeatmapWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FolioProvider()) { entry in
            ReadingHeatmapWidgetView(entry: entry)
        }
        .configurationDisplayName("Folio 阅读热力图")
        .description("GitHub 磁贴式阅读活动热力图、连续阅读天数与字数统计。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct FolioWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayBriefingWidget()
        ReadingHeatmapWidget()
    }
}
