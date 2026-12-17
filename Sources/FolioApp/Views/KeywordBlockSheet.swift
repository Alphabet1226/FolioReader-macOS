import SwiftUI

public struct KeywordBlockSheet: View {
    @EnvironmentObject var store: FolioStore
    @Environment(\.dismiss) private var dismiss

    let draft: KeywordBlockDraft
    @State private var keyword: String
    @State private var target: FilterTarget
    @State private var scope: FilterScope = .feed
    @State private var isCaseSensitive: Bool = false
    private let tokens: [String]

    public init(draft: KeywordBlockDraft) {
        self.draft = draft
        _keyword = State(initialValue: draft.suggestedKeyword)
        _target = State(initialValue: draft.target)
        self.tokens = KeywordTokenizer.extractTokens(from: draft.sourceText, maxCount: 28)
    }

    public var body: some View {
        let p = store.palette
        let matchCount = store.previewMatchCount(
            keyword: keyword,
            target: target,
            scope: scope,
            feedId: scope == .feed ? draft.article.feedId : nil
        )

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(p.accentSoft)
                        .frame(width: 34, height: 34)
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 14))
                        .foregroundColor(p.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.target == .title ? "拦截标题词" : "拦截正文词")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                    Text(draft.feedTitle)
                        .font(.system(size: 12))
                        .foregroundColor(p.inkMuted)
                }
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(p.inkMuted)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(p.elevated))
                }
                .buttonStyle(.plain)
            }

            if !tokens.isEmpty {
                FlowChipLayout(spacing: 7) {
                    ForEach(tokens, id: \.self) { tok in
                        let selected = keyword.caseInsensitiveCompare(tok) == .orderedSame
                        Button(action: { keyword = tok }) {
                            Text(tok)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxHeight: 115)
            }

            TextField("关键词", text: $keyword)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(p.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(p.elevated))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(p.accent.opacity(0.4), lineWidth: 1))

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("拦截位置")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(p.inkSecondary)
                    HStack(spacing: 6) {
                        ForEach(FilterTarget.allCases, id: \.self) { t in
                            Button(action: { target = t }) {
                                Text(t.displayName)
                                    .font(.system(size: 11.5, weight: target == t ? .semibold : .regular))
                                    .foregroundColor(target == t ? .white : p.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(target == t ? p.accent : p.elevated))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                scopeButton(title: "仅「\(draft.feedTitle)」", selected: scope == .feed, palette: p) { scope = .feed }
                scopeButton(title: "全局", selected: scope == .global, palette: p) { scope = .global }
            }

            HStack {
                Toggle("区分大小写", isOn: $isCaseSensitive)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                    .foregroundColor(p.inkSecondary)

                Spacer()

                Button("取消") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .buttonStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundColor(p.inkSecondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)

                Button(action: {
                    store.addFilterRule(
                        keyword: keyword,
                        target: target,
                        scope: scope,
                        feedId: scope == .feed ? draft.article.feedId : nil,
                        isCaseSensitive: isCaseSensitive
                    )
                    dismiss()
                }) {
                    Text(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "确认拦截" : "拦截（命中 \(matchCount) 篇）")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? p.inkMuted : p.accent))
                }
                .buttonStyle(.plain)
                .disabled(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: [])
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(p.surface)
    }

    private func scopeButton(title: String, selected: Bool, palette p: EditorialPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(selected ? p.accent : p.inkPrimary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundColor(selected ? p.accent : p.inkMuted)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? p.accentSoft : p.elevated)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(selected ? p.accent : Color.clear, lineWidth: 1.2))
            )
        }
        .buttonStyle(.plain)
    }
}

public struct ImageBlockSheet: View {
    @EnvironmentObject var store: FolioStore
    @Environment(\.dismiss) private var dismiss

    let draft: ImageBlockDraft
    @State private var globalScope: Bool = false

    public init(draft: ImageBlockDraft) {
        self.draft = draft
    }

    public var body: some View {
        let p = store.palette
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(p.accentSoft).frame(width: 34, height: 34)
                    Image(systemName: "photo.badge.minus")
                        .font(.system(size: 14))
                        .foregroundColor(p.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("屏蔽重复图片")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundColor(p.inkPrimary)
                    Text("今后将自动隐藏该图片（含列表缩略图）")
                        .font(.system(size: 12))
                        .foregroundColor(p.inkMuted)
                }
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(p.inkMuted)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(p.elevated))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                if let u = URL(string: draft.imageUrl) {
                    AsyncImage(url: u) { phase in
                        if case .success(let img) = phase {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            p.elevated
                        }
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Text(draft.imageUrl)
                    .font(.system(size: 11.5))
                    .foregroundColor(p.inkSecondary)
                    .lineLimit(2)
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(p.elevated))

            HStack(spacing: 10) {
                scopeBtn("仅「\(draft.feedTitle)」", selected: !globalScope, palette: p) { globalScope = false }
                scopeBtn("全局屏蔽", selected: globalScope, palette: p) { globalScope = true }
            }

            Button(action: {
                store.addBlockedImage(url: draft.imageUrl, feedId: globalScope ? nil : draft.article.feedId)
                dismiss()
            }) {
                Text("确认屏蔽此图片")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(p.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(22)
        .frame(width: 440)
        .background(p.surface)
    }

    private func scopeBtn(_ title: String, selected: Bool, palette p: EditorialPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(selected ? p.accent : p.inkPrimary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12.5))
                    .foregroundColor(selected ? p.accent : p.inkMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? p.accentSoft : p.elevated)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(selected ? p.accent : Color.clear, lineWidth: 1.2))
            )
        }
        .buttonStyle(.plain)
    }
}

public struct FlowChipLayout: Layout {
    var spacing: CGFloat = 6

    public init(spacing: CGFloat = 6) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 440
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
