import SwiftUI

public struct FilterStudioView: View {
    @EnvironmentObject var store: FolioStore
    @State private var selectedTab: Int = 0
    @State private var scopeFilter: Int = 0

    @State private var newKeyword: String = ""
    @State private var newTarget: FilterTarget = .title
    @State private var newScope: FilterScope = .global
    @State private var selectedFeedId: String = ""

    public init() {}

    public var body: some View {
        let p = store.palette
        let filteredRules = store.filterRules.filter { rule in
            switch scopeFilter {
            case 1: return rule.scope == .global
            case 2: return rule.scope == .feed
            default: return true
            }
        }

        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    Text("拦截记录与规则")
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                    Spacer()

                    HStack(spacing: 4) {
                        tabButton("已拦截 (\(store.mutedArticles.count))", active: selectedTab == 0, palette: p) { selectedTab = 0 }
                        tabButton("规则 (\(store.filterRules.count))", active: selectedTab == 1, palette: p) { selectedTab = 1 }
                        tabButton("图片 (\(store.blockedImages.count))", active: selectedTab == 2, palette: p) { selectedTab = 2 }
                    }
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.elevated))
                }

                if selectedTab == 0 {
                    let muted = store.mutedArticles
                    if muted.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "checkmark.seal")
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(p.inkMuted)
                            Text("暂无被拦截的文章")
                                .font(.system(size: 14.5, weight: .semibold, design: .serif))
                                .foregroundColor(p.inkPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    } else if selectedTab == 2 {
                    if store.blockedImages.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.badge.minus")
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(p.inkMuted)
                            Text("长按或右键文章图片即可屏蔽重复图片")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(p.inkMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(store.blockedImages) { imgRule in
                                HStack(spacing: 12) {
                                    if let u = URL(string: imgRule.imageUrl) {
                                        AsyncImage(url: u) { phase in
                                            if case .success(let img) = phase {
                                                img.resizable().aspectRatio(contentMode: .fill)
                                            } else {
                                                p.elevated
                                            }
                                        }
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(imgRule.imageUrl)
                                            .font(.system(size: 12))
                                            .foregroundColor(p.inkPrimary)
                                            .lineLimit(2)
                                        let scopeLabel = imgRule.feedId == nil
                                            ? "全局"
                                            : (store.feed(for: imgRule.feedId ?? "")?.title ?? "指定源")
                                        EditorialBadge(scopeLabel, fg: p.accent, bg: p.accentSoft)
                                    }
                                    Spacer()
                                    Button(action: { store.deleteBlockedImage(id: imgRule.id) }) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12.5))
                                            .foregroundColor(p.danger)
                                            .frame(width: 28, height: 28)
                                            .background(Circle().fill(p.elevated))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.hairline, lineWidth: 1))
                            }
                        }
                    }
                } else {
                        VStack(spacing: 10) {
                            ForEach(muted, id: \.article.id) { item in
                                let rule = item.detail.rule
                                let feedTitle = store.feed(for: item.article.feedId)?.title ?? "订阅"
                                let scopeLabel = rule.scope == .global ? "全局规则" : "单源：\(store.feed(for: rule.feedId ?? "")?.title ?? feedTitle)"

                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Text("\(feedTitle) · \(DateKeyFormatter.relativeString(from: item.article.publishedAt))")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(p.inkMuted)
                                        EditorialBadge(scopeLabel, fg: p.inkSecondary, bg: p.elevated)
                                        Spacer()
                                    }

                                    Text(item.article.title)
                                        .font(.system(size: 15, weight: .semibold, design: .serif))
                                        .foregroundColor(p.inkPrimary)
                                        .lineLimit(2)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("拦截原因：\(item.detail.matchedLocation)命中「\(rule.keyword)」")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(p.danger)
                                        if let snip = item.detail.snippet, !snip.isEmpty {
                                            Text(snip)
                                                .font(.system(size: 11.5))
                                                .foregroundColor(p.inkSecondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(p.danger.opacity(0.08)))

                                    HStack(spacing: 10) {
                                        Button("放行此文") {
                                            store.unblockArticle(id: item.article.id)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(p.accent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(p.accentSoft))

                                        Button("停用规则") {
                                            store.toggleFilterRule(id: rule.id)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(p.inkSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(p.elevated))

                                        Spacer()

                                        Button("阅读 →") {
                                            store.unblockArticle(id: item.article.id)
                                            store.destination = .allArticles
                                            store.selectArticle(item.article)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 12))
                                        .foregroundColor(p.inkMuted)
                                    }
                                }
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.hairline, lineWidth: 1))
                            }
                        }
                    }
                } else if selectedTab == 2 {
                    if store.blockedImages.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.badge.minus")
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(p.inkMuted)
                            Text("长按或右键文章图片即可屏蔽重复图片")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(p.inkMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(store.blockedImages) { imgRule in
                                HStack(spacing: 12) {
                                    if let u = URL(string: imgRule.imageUrl) {
                                        AsyncImage(url: u) { phase in
                                            if case .success(let img) = phase {
                                                img.resizable().aspectRatio(contentMode: .fill)
                                            } else {
                                                p.elevated
                                            }
                                        }
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(imgRule.imageUrl)
                                            .font(.system(size: 12))
                                            .foregroundColor(p.inkPrimary)
                                            .lineLimit(2)
                                        let scopeLabel = imgRule.feedId == nil
                                            ? "全局"
                                            : (store.feed(for: imgRule.feedId ?? "")?.title ?? "指定源")
                                        EditorialBadge(scopeLabel, fg: p.accent, bg: p.accentSoft)
                                    }
                                    Spacer()
                                    Button(action: { store.deleteBlockedImage(id: imgRule.id) }) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12.5))
                                            .foregroundColor(p.danger)
                                            .frame(width: 28, height: 28)
                                            .background(Circle().fill(p.elevated))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.hairline, lineWidth: 1))
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            TextField("输入拦截关键词", text: $newKeyword)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))
                                .foregroundColor(p.inkPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.canvas))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(p.hairline, lineWidth: 1))

                            Picker("位置", selection: $newTarget) {
                                ForEach(FilterTarget.allCases, id: \.self) { t in
                                    Text(t.displayName).tag(t)
                                }
                            }
                            .frame(width: 112)

                            Picker("范围", selection: $newScope) {
                                Text("全局").tag(FilterScope.global)
                                Text("单源").tag(FilterScope.feed)
                            }
                            .frame(width: 96)

                            if newScope == .feed {
                                Picker("订阅源", selection: $selectedFeedId) {
                                    ForEach(store.feeds) { f in
                                        Text(f.title).tag(f.id)
                                    }
                                }
                                .frame(width: 140)
                                .onAppear {
                                    if selectedFeedId.isEmpty { selectedFeedId = store.feeds.first?.id ?? "" }
                                }
                            }

                            Button(action: {
                                let fid = newScope == .feed ? (selectedFeedId.isEmpty ? store.feeds.first?.id : selectedFeedId) : nil
                                store.addFilterRule(keyword: newKeyword, target: newTarget, scope: newScope, feedId: fid)
                                newKeyword = ""
                            }) {
                                Text("添加")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(newKeyword.trimmingCharacters(in: .whitespaces).isEmpty ? p.inkMuted : p.accent))
                            }
                            .buttonStyle(.plain)
                            .disabled(newKeyword.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))

                    HStack(spacing: 8) {
                        scopeChip("全部", active: scopeFilter == 0, palette: p) { scopeFilter = 0 }
                        scopeChip("全局", active: scopeFilter == 1, palette: p) { scopeFilter = 1 }
                        scopeChip("单源", active: scopeFilter == 2, palette: p) { scopeFilter = 2 }
                        Spacer()
                    }

                    if filteredRules.isEmpty {
                        VStack(spacing: 10) {
                            Text("暂无规则")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(p.inkMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    } else if selectedTab == 2 {
                    if store.blockedImages.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.badge.minus")
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(p.inkMuted)
                            Text("长按或右键文章图片即可屏蔽重复图片")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(p.inkMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(store.blockedImages) { imgRule in
                                HStack(spacing: 12) {
                                    if let u = URL(string: imgRule.imageUrl) {
                                        AsyncImage(url: u) { phase in
                                            if case .success(let img) = phase {
                                                img.resizable().aspectRatio(contentMode: .fill)
                                            } else {
                                                p.elevated
                                            }
                                        }
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(imgRule.imageUrl)
                                            .font(.system(size: 12))
                                            .foregroundColor(p.inkPrimary)
                                            .lineLimit(2)
                                        let scopeLabel = imgRule.feedId == nil
                                            ? "全局"
                                            : (store.feed(for: imgRule.feedId ?? "")?.title ?? "指定源")
                                        EditorialBadge(scopeLabel, fg: p.accent, bg: p.accentSoft)
                                    }
                                    Spacer()
                                    Button(action: { store.deleteBlockedImage(id: imgRule.id) }) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12.5))
                                            .foregroundColor(p.danger)
                                            .frame(width: 28, height: 28)
                                            .background(Circle().fill(p.elevated))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.hairline, lineWidth: 1))
                            }
                        }
                    }
                } else {
                        VStack(spacing: 0) {
                            ForEach(filteredRules) { rule in
                                HStack(spacing: 14) {
                                    Toggle("", isOn: Binding(
                                        get: { rule.isEnabled },
                                        set: { _ in store.toggleFilterRule(id: rule.id) }
                                    ))
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .scaleEffect(0.8)

                                    HStack(spacing: 8) {
                                        Text("「\(rule.keyword)」")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(rule.isEnabled ? p.inkPrimary : p.inkMuted)

                                        EditorialBadge(rule.target.shortLabel, fg: p.accent, bg: p.accentSoft)

                                        let scopeLabel = rule.scope == .global
                                            ? "全局"
                                            : (store.feed(for: rule.feedId ?? "")?.title ?? "指定源")
                                        EditorialBadge(scopeLabel, fg: p.inkSecondary, bg: p.elevated)
                                        EditorialBadge("\(rule.hitCount) 篇", fg: p.inkMuted, bg: p.elevated)
                                    }

                                    Spacer()

                                    Button(action: { store.deleteFilterRule(id: rule.id) }) {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12.5))
                                            .foregroundColor(p.danger.opacity(0.8))
                                            .frame(width: 28, height: 28)
                                            .background(Circle().fill(p.elevated))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)

                                if rule.id != filteredRules.last?.id {
                                    Rectangle().fill(p.hairline).frame(height: 1).padding(.horizontal, 16)
                                }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(p.canvas)
    }

    private func tabButton(_ title: String, active: Bool, palette p: EditorialPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .regular))
                .foregroundColor(active ? p.inkPrimary : p.inkSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(active ? p.surface : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func scopeChip(_ title: String, active: Bool, palette p: EditorialPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .regular))
                .foregroundColor(active ? .white : p.inkSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(active ? p.accent : p.elevated))
        }
        .buttonStyle(.plain)
    }
}
