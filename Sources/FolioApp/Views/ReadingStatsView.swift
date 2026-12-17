import SwiftUI

public struct ReadingStatsView: View {
    @EnvironmentObject var store: FolioStore
    @State private var selectedDayKey: String = DateKeyFormatter.key()

    public init() {}

    public var body: some View {
        let p = store.palette
        let statsByKey = Dictionary(uniqueKeysWithValues: store.dailyStats.map { ($0.dateKey, $0) })
        let inspectedStat = statsByKey[selectedDayKey] ?? DailyReadingStat(dateKey: selectedDayKey)
        let avgSpeed = store.totalReadingSeconds >= 60
            ? Int(Double(store.totalWordsRead) / (Double(store.totalReadingSeconds) / 60.0))
            : 0

        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("阅读洞察与热力图")
                            .font(.system(size: 24, weight: .bold, design: .serif))
                            .foregroundColor(p.inkPrimary)
                        Text("\(store.literaryMilestoneText) · 每次深度阅读都会在这里沉淀为清晰足迹")
                            .font(.system(size: 13))
                            .foregroundColor(p.inkSecondary)
                    }
                    Spacer()
                    EditorialBadge(
                        "连续阅读 \(store.currentStreakDays) 天 · 最长 \(store.longestStreakDays) 天",
                        fg: p.accent,
                        bg: p.accentSoft
                    )
                }

                HStack(spacing: 14) {
                    kpiCard(
                        icon: "clock.fill",
                        title: "累计阅读时长",
                        value: DateKeyFormatter.formatDuration(store.totalReadingSeconds),
                        sub: "今日 \(DateKeyFormatter.formatDuration(store.todayStat.readingSeconds))",
                        palette: p
                    )
                    kpiCard(
                        icon: "character.book.closed.fill",
                        title: "累计阅读字数",
                        value: DateKeyFormatter.formatWordCount(store.totalWordsRead),
                        sub: "今日 \(DateKeyFormatter.formatWordCount(store.todayStat.wordsRead))",
                        palette: p
                    )
                    kpiCard(
                        icon: "doc.richtext.fill",
                        title: "完读文章数",
                        value: "\(store.totalArticlesRead) 篇",
                        sub: "今日 \(store.todayStat.articlesRead) 篇",
                        palette: p
                    )
                    kpiCard(
                        icon: "speedometer",
                        title: "平均阅读速度",
                        value: avgSpeed > 0 ? "\(avgSpeed) 字/分" : "—",
                        sub: "自动排除后台与挂机时间",
                        palette: p
                    )
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("年度阅读热力图")
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .foregroundColor(p.inkPrimary)
                            Text("点击任意磁贴查看当日阅读时长与字数明细")
                                .font(.system(size: 11.5))
                                .foregroundColor(p.inkMuted)
                        }
                        Spacer()

                        HStack(spacing: 10) {
                            Text(inspectedStat.dateKey)
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(p.inkPrimary)
                            Text("时长 \(DateKeyFormatter.formatDuration(inspectedStat.readingSeconds))")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.accent)
                            Text("字数 \(DateKeyFormatter.formatWordCount(inspectedStat.wordsRead))")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.success)
                            Text("\(inspectedStat.articlesRead) 篇")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundColor(p.inkSecondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(p.elevated))
                    }

                    GitHubHeatmapGrid(
                        weeksCount: 52,
                        statsByKey: statsByKey,
                        selectedKey: $selectedDayKey,
                        palette: p
                    )

                    HStack(spacing: 6) {
                        Spacer()
                        Text("少")
                            .font(.system(size: 10.5))
                            .foregroundColor(p.inkMuted)
                        ForEach(0..<5, id: \.self) { level in
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(p.heatmapLevels[level])
                                .frame(width: 11, height: 11)
                        }
                        Text("多")
                            .font(.system(size: 10.5))
                            .foregroundColor(p.inkMuted)
                    }
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.surface))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.hairline, lineWidth: 1))

                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("近 14 天阅读字数趋势")
                            .font(.system(size: 14.5, weight: .semibold, design: .serif))
                            .foregroundColor(p.inkPrimary)

                        let recent14 = lastNDays(14, statsByKey: statsByKey)
                        let maxWords = max(500, recent14.map(\.wordsRead).max() ?? 500)

                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(recent14) { day in
                                VStack(spacing: 5) {
                                    let ratio = CGFloat(day.wordsRead) / CGFloat(maxWords)
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(day.dateKey == selectedDayKey ? p.accent : p.heatmapLevels[day.wordsRead > 0 ? 3 : 0])
                                        .frame(maxWidth: .infinity)
                                        .frame(height: max(6, ratio * 116))
                                        .onTapGesture { selectedDayKey = day.dateKey }
                                    Text(String(day.dateKey.suffix(2)))
                                        .font(.system(size: 9.5).monospacedDigit())
                                        .foregroundColor(p.inkMuted)
                                }
                            }
                        }
                        .frame(height: 140)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.hairline, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("高频精读订阅源")
                            .font(.system(size: 14.5, weight: .semibold, design: .serif))
                            .foregroundColor(p.inkPrimary)

                        let topFeeds = Array(store.topFeedBreakdowns.prefix(5))
                        if topFeeds.isEmpty {
                            Text("开始阅读文章后，这里会展示你最常深度阅读的订阅源。")
                                .font(.system(size: 12))
                                .foregroundColor(p.inkMuted)
                                .padding(.vertical, 24)
                        } else {
                            let maxSec = max(1, topFeeds.map(\.readingSeconds).max() ?? 1)
                            VStack(spacing: 10) {
                                ForEach(topFeeds) { item in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(item.feedTitle)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundColor(p.inkPrimary)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(DateKeyFormatter.formatDuration(item.readingSeconds)) · \(DateKeyFormatter.formatWordCount(item.wordsRead))")
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundColor(p.inkMuted)
                                        }
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(p.elevated)
                                                Capsule()
                                                    .fill(p.accent)
                                                    .frame(width: max(8, geo.size.width * CGFloat(item.readingSeconds) / CGFloat(maxSec)))
                                            }
                                        }
                                        .frame(height: 5)
                                    }
                                }
                            }
                        }
                    }
                    .padding(18)
                    .frame(width: 320)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.hairline, lineWidth: 1))
                }
            }
            .padding(28)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(p.canvas)
    }

    private func kpiCard(icon: String, title: String, value: String, sub: String, palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(p.accent)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(p.inkSecondary)
            }
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .serif).monospacedDigit())
                .foregroundColor(p.inkPrimary)
            Text(sub)
                .font(.system(size: 11))
                .foregroundColor(p.inkMuted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
    }

    private func lastNDays(_ n: Int, statsByKey: [String: DailyReadingStat]) -> [DailyReadingStat] {
        let cal = Calendar.current
        let today = Date()
        return (0..<n).reversed().compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = DateKeyFormatter.key(for: d)
            return statsByKey[key] ?? DailyReadingStat(dateKey: key)
        }
    }
}

public struct GitHubHeatmapGrid: View {
    let weeksCount: Int
    let statsByKey: [String: DailyReadingStat]
    @Binding var selectedKey: String
    let palette: EditorialPalette

    public var body: some View {
        let grid = buildCalendarColumns()

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("").font(.system(size: 9)).frame(height: 12)
                    ForEach(0..<7, id: \.self) { row in
                        Text(row == 1 ? "一" : (row == 3 ? "三" : (row == 5 ? "五" : "")))
                            .font(.system(size: 9))
                            .foregroundColor(palette.inkMuted)
                            .frame(width: 14, height: 12)
                    }
                }

                HStack(alignment: .top, spacing: 3.5) {
                    ForEach(Array(grid.enumerated()), id: \.offset) { _, col in
                        VStack(alignment: .leading, spacing: 3.5) {
                            Text(col.monthLabel)
                                .font(.system(size: 9.5))
                                .foregroundColor(palette.inkMuted)
                                .frame(height: 12, alignment: .leading)

                            ForEach(col.days, id: \.key) { day in
                                let stat = statsByKey[day.key]
                                let secs = stat?.readingSeconds ?? 0
                                let isSelected = selectedKey == day.key
                                RoundedRectangle(cornerRadius: 2.8, style: .continuous)
                                    .fill(day.isFuture ? Color.clear : palette.heatmapColor(for: secs))
                                    .frame(width: 12, height: 12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 2.8, style: .continuous)
                                            .stroke(isSelected ? palette.accent : Color.clear, lineWidth: 1.5)
                                    )
                                    .help("\(day.key)：\(DateKeyFormatter.formatDuration(secs)) · \(DateKeyFormatter.formatWordCount(stat?.wordsRead ?? 0))")
                                    .onTapGesture {
                                        if !day.isFuture { selectedKey = day.key }
                                    }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private struct DayCell {
        let key: String
        let isFuture: Bool
    }

    private struct WeekColumn {
        let monthLabel: String
        let days: [DayCell]
    }

    private func buildCalendarColumns() -> [WeekColumn] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1 = Sun ... 7 = Sat
        let daysToEndOfWeek = 7 - weekday
        let gridEnd = cal.date(byAdding: .day, value: daysToEndOfWeek, to: today)!
        let totalDays = weeksCount * 7
        let gridStart = cal.date(byAdding: .day, value: -(totalDays - 1), to: gridEnd)!

        var columns: [WeekColumn] = []
        var lastMonth = -1

        for w in 0..<weeksCount {
            var cells: [DayCell] = []
            var monthLabel = ""
            for d in 0..<7 {
                let date = cal.date(byAdding: .day, value: w * 7 + d, to: gridStart)!
                let m = cal.component(.month, from: date)
                if d == 0 && m != lastMonth {
                    monthLabel = "\(m)月"
                    lastMonth = m
                }
                let key = DateKeyFormatter.key(for: date)
                cells.append(DayCell(key: key, isFuture: date > today))
            }
            columns.append(WeekColumn(monthLabel: monthLabel, days: cells))
        }
        return columns
    }
}
