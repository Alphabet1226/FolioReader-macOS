import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct SettingsAndSyncView: View {
    @EnvironmentObject var store: FolioStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: Int = 0
    @State private var inoreaderDraft: InoreaderConfig = InoreaderConfig()
    @State private var webdavDraft: WebDAVConfig = WebDAVConfig()
    @State private var testStatusMessage: String?
    @State private var isTestingWebDAV: Bool = false

    public init() {}

    public var body: some View {
        let p = store.palette

        VStack(spacing: 0) {
            HStack {
                Text("设置")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundColor(p.inkPrimary)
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
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            HStack(spacing: 6) {
                tabPill("Inoreader", index: 0, palette: p)
                tabPill("同步", index: 1, palette: p)
                tabPill("WebDAV", index: 2, palette: p)
                tabPill("备份", index: 3, palette: p)
                tabPill("外观", index: 4, palette: p)
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 12)

            Rectangle().fill(p.hairline).frame(height: 1)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 18) {
                    if selectedTab == 0 {
                        inoreaderSection(palette: p)
                    } else if selectedTab == 1 {
                        syncSettingsSection(palette: p)
                    } else if selectedTab == 2 {
                        webdavSection(palette: p)
                    } else if selectedTab == 3 {
                        manualBackupSection(palette: p)
                    } else {
                        appearanceSection(palette: p)
                    }
                }
                .padding(22)
            }
        }
        .frame(width: 560, height: 520)
        .background(p.surface)
        .onAppear {
            inoreaderDraft = store.inoreaderConfig
            webdavDraft = store.webdavConfig
        }
    }

    private func tabPill(_ title: String, index: Int, palette p: EditorialPalette) -> some View {
        Button(action: { selectedTab = index }) {
            Text(title)
                .font(.system(size: 12.5, weight: selectedTab == index ? .semibold : .regular))
                .foregroundColor(selectedTab == index ? .white : p.inkSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(selectedTab == index ? p.accent : p.elevated))
        }
        .buttonStyle(.plain)
    }

    private func inoreaderSection(palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Toggle("启用 Inoreader", isOn: $inoreaderDraft.isEnabled)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                Spacer()
                if let devUrl = URL(string: "https://www.inoreader.com/preferences/developer") {
                    Link("开发者页 ↗", destination: devUrl)
                        .font(.system(size: 12))
                        .foregroundColor(p.accent)
                }
            }

            Picker("认证方式", selection: $inoreaderDraft.authMode) {
                ForEach(InoreaderAuthMode.allCases, id: \.self) { m in
                    Text(m.displayName).tag(m)
                }
            }
            .pickerStyle(.segmented)

            labeledField(inoreaderDraft.authMode == .bearerToken ? "App ID" : "App ID (必填)", text: $inoreaderDraft.appId, placeholder: "1000001234", palette: p)
            labeledField(inoreaderDraft.authMode == .bearerToken ? "App Key" : "App Key (必填)", text: $inoreaderDraft.appKey, placeholder: "AppKey", palette: p)

            if inoreaderDraft.authMode == .webOAuth {
                labeledField("回调地址 (Redirect URI)", text: $inoreaderDraft.redirectUri, placeholder: "http://localhost:19482/callback", palette: p)

                if !inoreaderDraft.accessToken.isEmpty {
                    HStack {
                        Text("已获取网页授权 Token")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(p.success)
                        Spacer()
                        Button("清除") {
                            inoreaderDraft.accessToken = ""
                            inoreaderDraft.refreshToken = ""
                            inoreaderDraft.tokenExpiresAt = 0
                            store.saveInoreaderConfig(inoreaderDraft)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundColor(p.danger)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))
                }

                HStack {
                    Spacer()
                    Button(store.isAuthorizingInoreader ? "等待网页授权…" : "前往网页授权") {
                        inoreaderDraft.isEnabled = true
                        inoreaderDraft.authMode = .webOAuth
                        store.startInoreaderWebOAuth(config: inoreaderDraft)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))

                    if !inoreaderDraft.accessToken.isEmpty {
                        Button("立即同步") {
                            inoreaderDraft.isEnabled = true
                            store.saveInoreaderConfig(inoreaderDraft)
                            Task { await store.syncAllFeeds() }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(p.inkPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))
                    }
                }
            } else if inoreaderDraft.authMode == .bearerToken {
                labeledField("Access Token", text: $inoreaderDraft.accessToken, placeholder: "Bearer Token", isSecure: true, palette: p)
                saveAndSyncRow(palette: p)
            } else {
                labeledField("邮箱", text: $inoreaderDraft.email, placeholder: "name@example.com", palette: p)
                labeledField("密码", text: $inoreaderDraft.password, placeholder: "密码", isSecure: true, palette: p)
                saveAndSyncRow(palette: p)
            }
        }
    }

    private func saveAndSyncRow(palette p: EditorialPalette) -> some View {
        HStack {
            if inoreaderDraft.lastSyncedAt > 0 {
                Text("上次同步：\(DateKeyFormatter.relativeString(from: inoreaderDraft.lastSyncedAt))")
                    .font(.system(size: 11.5))
                    .foregroundColor(p.inkMuted)
            }
            Spacer()
            Button("保存并同步") {
                inoreaderDraft.isEnabled = true
                if inoreaderDraft.authMode == .clientLogin {
                    inoreaderDraft.clientLoginAuthToken = ""
                }
                store.saveInoreaderConfig(inoreaderDraft)
                Task { await store.syncAllFeeds() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))
        }
    }

    private func syncSettingsSection(palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("每次同步文章数量")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                Text("作用于本地订阅与 Inoreader 单次拉取上限")
                    .font(.system(size: 11.5))
                    .foregroundColor(p.inkMuted)
                HStack(spacing: 10) {
                    ForEach([50, 100, 250, 500], id: \.self) { limit in
                        let selected = store.preferences.syncArticleLimit == limit
                        Button(action: {
                            var prefs = store.preferences
                            prefs.syncArticleLimit = limit
                            store.savePreferences(prefs)
                        }) {
                            Text("\(limit) 篇")
                                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Rectangle().fill(p.hairline).frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                Text("后台自动同步（用于订阅通知）")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                HStack(spacing: 8) {
                    ForEach([(0, "关闭"), (15, "15分"), (30, "30分"), (60, "1小时"), (120, "2小时")], id: \.0) { mins, label in
                        let selected = store.preferences.autoSyncIntervalMinutes == mins
                        Button(action: {
                            var prefs = store.preferences
                            prefs.autoSyncIntervalMinutes = mins
                            store.savePreferences(prefs)
                        }) {
                            Text(label)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button("立即同步全部订阅源") {
                Task { await store.syncAllFeeds() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))
        }
    }

    private func webdavSection(palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("启用 WebDAV 同步", isOn: $webdavDraft.isEnabled)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(p.inkPrimary)

            labeledField("服务器地址", text: $webdavDraft.serverUrl, placeholder: "https://dav.jianguoyun.com/dav/", palette: p)
            labeledField("账号", text: $webdavDraft.username, placeholder: "user@example.com", palette: p)
            labeledField("应用密码", text: $webdavDraft.password, placeholder: "密码", isSecure: true, palette: p)
            labeledField("远程路径", text: $webdavDraft.remotePath, placeholder: "Folio/folio-sync-v1.json", palette: p)

            if let msg = testStatusMessage {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundColor(msg.contains("成功") ? p.success : p.danger)
            }

            HStack {
                Button(isTestingWebDAV ? "测试中…" : "测试连接") {
                    store.saveWebDAVConfig(webdavDraft)
                    isTestingWebDAV = true
                    Task {
                        let res = await store.testWebDAV()
                        isTestingWebDAV = false
                        switch res {
                        case .success(let s): testStatusMessage = s
                        case .failure(let e): testStatusMessage = e.localizedDescription
                        }
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(p.inkPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))

                Spacer()

                Button("保存并同步") {
                    webdavDraft.isEnabled = true
                    store.saveWebDAVConfig(webdavDraft)
                    Task { await store.syncWithWebDAV() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))
            }
        }
    }

    private func manualBackupSection(palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("配置快照 (.json)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                HStack(spacing: 12) {
                    Button(action: exportJSONBackup) {
                        Label("导出 JSON", systemImage: "square.and.arrow.up")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))
                    }
                    .buttonStyle(.plain)

                    Button(action: importJSONBackup) {
                        Label("导入 JSON", systemImage: "square.and.arrow.down")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(p.inkPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(p.canvas))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(p.hairline, lineWidth: 1))

            VStack(alignment: .leading, spacing: 10) {
                Text("OPML 订阅源 (.opml)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(p.inkPrimary)
                HStack(spacing: 12) {
                    Button(action: exportOPML) {
                        Label("导出 OPML", systemImage: "doc.badge.arrow.up")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(p.inkPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))
                    }
                    .buttonStyle(.plain)

                    Button(action: importOPML) {
                        Label("导入 OPML", systemImage: "doc.badge.plus")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(p.inkPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(p.elevated))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(p.canvas))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(p.hairline, lineWidth: 1))
        }
    }

    private func appearanceSection(palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Toggle("跟随系统主题（深色时自动切换深墨暗夜）", isOn: Binding(
                get: { store.preferences.followSystemTheme },
                set: { val in
                    var prefs = store.preferences
                    prefs.followSystemTheme = val
                    store.savePreferences(prefs)
                }
            ))
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundColor(p.inkPrimary)

            VStack(alignment: .leading, spacing: 8) {
                Text("主题")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(p.inkSecondary)
                HStack(spacing: 12) {
                    ForEach(ReaderThemeMode.allCases, id: \.self) { mode in
                        let sample = EditorialPalette.forMode(mode)
                        let selected = store.preferences.theme == mode
                        Button(action: {
                            var prefs = store.preferences
                            prefs.theme = mode
                            if mode == .obsidianOLED { prefs.followSystemTheme = false }
                            store.savePreferences(prefs)
                        }) {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(sample.canvas)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .overlay(
                                        Text("文")
                                            .font(.system(size: 15, weight: .bold, design: .serif))
                                            .foregroundColor(sample.inkPrimary)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(selected ? sample.accent : sample.hairline, lineWidth: selected ? 2 : 1)
                                    )
                                Text(mode.displayName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                    .foregroundColor(selected ? p.accent : p.inkSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("字体与字重")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(p.inkSecondary)
                HStack(spacing: 10) {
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
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(ReaderFontWeightOption.allCases, id: \.self) { opt in
                        let selected = store.preferences.fontWeight == opt.rawValue
                        Button(action: {
                            var prefs = store.preferences
                            prefs.fontWeight = opt.rawValue
                            store.savePreferences(prefs)
                        }) {
                            Text(opt.label)
                                .font(EditorialTypography.readerFont(family: store.preferences.fontFamily, size: 12, weight: EditorialTypography.swiftWeight(for: opt.rawValue)))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("文章列表视图")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(p.inkSecondary)
                HStack(spacing: 10) {
                    ForEach(ArticleDensity.allCases, id: \.self) { density in
                        let selected = store.preferences.articleDensity == density
                        Button(action: {
                            var prefs = store.preferences
                            prefs.articleDensity = density
                            store.savePreferences(prefs)
                        }) {
                            Text(density.displayName)
                                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                .foregroundColor(selected ? .white : p.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? p.accent : p.elevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func labeledField(_ label: String, text: Binding<String>, placeholder: String, isSecure: Bool = false, palette p: EditorialPalette) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(p.inkSecondary)
            Group {
                if isSecure {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundColor(p.inkPrimary)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.canvas))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(p.hairline, lineWidth: 1))
        }
    }

    private func exportJSONBackup() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "folio-backup-\(DateKeyFormatter.key()).json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try store.exportConfigJSONData()
                try data.write(to: url, options: .atomic)
                store.showToast("已导出 JSON")
            } catch {
                store.showToast("导出失败：\(error.localizedDescription)")
            }
        }
    }

    private func importJSONBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try store.importConfigJSONData(data, replace: false)
            } catch {
                store.showToast("导入失败：\(error.localizedDescription)")
            }
        }
    }

    private func exportOPML() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "folio-feeds-\(DateKeyFormatter.key()).opml"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.exportOPMLString().write(to: url, atomically: true, encoding: .utf8)
                store.showToast("已导出 OPML")
            } catch {
                store.showToast("导出失败：\(error.localizedDescription)")
            }
        }
    }

    private func importOPML() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            store.importOPMLData(data)
        }
    }
}

public struct AddFeedSheet: View {
    @EnvironmentObject var store: FolioStore
    @Environment(\.dismiss) private var dismiss

    @State private var urlText: String = ""
    @State private var folderText: String = "精选订阅"
    @State private var autoFetchFullText: Bool = false
    @State private var notifyOnNewArticles: Bool = false

    public init() {}

    public var body: some View {
        let p = store.palette
        VStack(alignment: .leading, spacing: 16) {
            Text("添加订阅源")
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundColor(p.inkPrimary)

            VStack(alignment: .leading, spacing: 6) {
                Text("订阅源地址").font(.system(size: 12, weight: .medium)).foregroundColor(p.inkSecondary)
                TextField("https://example.com/feed.xml", text: $urlText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.hairline, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("分类文件夹").font(.system(size: 12, weight: .medium)).foregroundColor(p.inkSecondary)
                TextField("分类", text: $folderText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.hairline, lineWidth: 1))
            }

            Toggle("自动获取全文", isOn: $autoFetchFullText)
                .font(.system(size: 13))
                .foregroundColor(p.inkPrimary)

            Toggle("新文章推送通知", isOn: $notifyOnNewArticles)
                .font(.system(size: 13))
                .foregroundColor(p.inkPrimary)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundColor(p.inkSecondary)
                    .padding(.horizontal, 12)
                Button("添加") {
                    let u = urlText
                    let f = folderText
                    let full = autoFetchFullText
                    let notify = notifyOnNewArticles
                    dismiss()
                    Task { await store.addLocalFeed(urlString: u, folder: f, autoFetchFullText: full, notifyOnNewArticles: notify) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(urlText.isEmpty ? p.inkMuted : p.accent))
                .disabled(urlText.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 440)
        .background(p.surface)
    }
}

public struct EditFeedSheet: View {
    @EnvironmentObject var store: FolioStore
    @Environment(\.dismiss) private var dismiss

    @State var feed: Feed

    public init(feed: Feed) {
        _feed = State(initialValue: feed)
    }

    public var body: some View {
        let p = store.palette
        VStack(alignment: .leading, spacing: 16) {
            Text("编辑订阅源")
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundColor(p.inkPrimary)

            VStack(alignment: .leading, spacing: 6) {
                Text("名称").font(.system(size: 12)).foregroundColor(p.inkSecondary)
                TextField("名称", text: $feed.title)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.hairline, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("分类文件夹").font(.system(size: 12)).foregroundColor(p.inkSecondary)
                TextField("分类", text: $feed.folder)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(p.hairline, lineWidth: 1))
            }

            Toggle("自动获取全文", isOn: $feed.autoFetchFullText)
                .font(.system(size: 13))
                .foregroundColor(p.inkPrimary)

            Toggle("新文章推送通知", isOn: $feed.notifyOnNewArticles)
                .font(.system(size: 13))
                .foregroundColor(p.inkPrimary)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundColor(p.inkSecondary)
                    .padding(.horizontal, 12)
                Button("保存") {
                    store.updateFeed(feed)
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(p.accent))
            }
        }
        .padding(22)
        .frame(width: 440)
        .background(p.surface)
    }
}
