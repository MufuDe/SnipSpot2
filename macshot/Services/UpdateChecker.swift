import Cocoa

/// 从 GitHub Releases 查新版 —— 我们 fork 之后不再走 Sparkle（SUFeedURL 已清空），
/// 「自动检查更新」这两项以前只是往 UserDefaults 写了个没人读的开关，这里把它接上。
final class UpdateChecker {

    static let shared = UpdateChecker()

    private let repo = "MufuDe/SnipSpot2"
    private let lastCheckKey = "lastUpdateCheckAt"
    private let dayInterval: TimeInterval = 24 * 60 * 60
    private var isChecking = false
    /// 手动检查时先弹的小浮窗：GitHub 慢的时候点「检查更新」会有十几秒没反应，
    /// 用户会以为点了没用，所以点下去立刻给一个「正在检查更新…」。
    private var checkPanel: UpdateProgressPanel?
    fileprivate var isInstalling = false
    fileprivate var downloader: UpdateDownloader?

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// 「自动检查更新」开关，默认开。统一套写 update.autoEnabled；旧键 SUEnableAutomaticChecks 保留兼容。
    var autoCheckEnabled: Bool {
        get {
            let d = UserDefaults.standard
            if d.object(forKey: "update.autoEnabled") == nil {
                return (d.object(forKey: "SUEnableAutomaticChecks") as? Bool) ?? true
            }
            return d.bool(forKey: "update.autoEnabled")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "update.autoEnabled")
            UserDefaults.standard.set(newValue, forKey: "SUEnableAutomaticChecks")
        }
    }

    /// 设置里「检查测试版更新」
    var includePrerelease: Bool {
        UserDefaults.standard.bool(forKey: "betaUpdatesEnabled")
    }

    // MARK: - 触发

    /// 启动后调用：一天最多自动查一次，静默失败。
    func autoCheckIfDue() {
        guard autoCheckEnabled else { return }
        if let last = UserDefaults.standard.object(forKey: lastCheckKey) as? Date,
           Date().timeIntervalSince(last) < autoUpdateInterval.seconds {
            return
        }
        check(silent: true)
    }

    // MARK: - 自动更新偏好

    /// 自动检查的开关与频率。键名统一 update.*；各应用 UserDefaults 相互独立，同名键不冲突。
    enum AutoInterval: String, CaseIterable {
        case daily, weekly, monthly

        var title: String {
            switch self {
            case .daily: return L("Daily")
            case .weekly: return L("Weekly")
            case .monthly: return L("Monthly")
            }
        }

        var seconds: TimeInterval {
            switch self {
            case .daily: return 24 * 60 * 60
            case .weekly: return 7 * 24 * 60 * 60
            case .monthly: return 30 * 24 * 60 * 60
            }
        }
    }

    var autoUpdateInterval: AutoInterval {
        get {
            let raw = UserDefaults.standard.string(forKey: "update.autoInterval") ?? ""
            return AutoInterval(rawValue: raw) ?? .weekly
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "update.autoInterval") }
    }

    /// 点「更新设置…」：自动检查开关 + 频率（每天／每周／每月，默认每周）。
    func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("Update Settings")
        alert.informativeText = L("With automatic checks off, SnipSpot2 only looks for updates when you choose \"Check for Updates…\".")
        alert.addButton(withTitle: L("OK"))
        alert.addButton(withTitle: L("Cancel"))

        let check = NSButton(checkboxWithTitle: L("Automatically check for updates"), target: nil, action: nil)
        check.state = autoCheckEnabled ? .on : .off
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 110, height: 26), pullsDown: false)
        popup.addItems(withTitles: AutoInterval.allCases.map(\.title))
        popup.selectItem(at: AutoInterval.allCases.firstIndex(of: autoUpdateInterval) ?? 1)
        let label = NSTextField(labelWithString: L("Check frequency:"))
        let row = NSStackView(views: [label, popup])
        row.orientation = .horizontal
        row.spacing = 8
        let box = NSStackView(views: [check, row])
        box.orientation = .vertical
        box.alignment = .leading
        box.spacing = 10
        box.frame = NSRect(x: 0, y: 0, width: 240, height: 58)
        alert.accessoryView = box

        if alert.runModal() == .alertFirstButtonReturn {
            autoCheckEnabled = check.state == .on
            let idx = max(0, min(popup.indexOfSelectedItem, AutoInterval.allCases.count - 1))
            autoUpdateInterval = AutoInterval.allCases[idx]
            if autoCheckEnabled { autoCheckIfDue() }
        }
    }

    private func closeCheckPanel() {
        checkPanel?.close()
        checkPanel = nil
    }

    /// 手动检查（菜单 / 设置里刚打开开关）
    func check(silent: Bool) {
        guard !isChecking else { return }
        isChecking = true
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=30") else {
            isChecking = false
            return
        }
        if !silent, checkPanel == nil {
            checkPanel = UpdateProgressPanel(text: L("Checking for updates…"))
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isChecking = false
                self.closeCheckPanel()
                UserDefaults.standard.set(Date(), forKey: self.lastCheckKey)
                if let error {
                    if !silent { self.presentError(error.localizedDescription) }
                    return
                }
                guard let data, let release = self.pickRelease(from: data) else {
                    if !silent { self.presentUpToDate(latest: nil) }
                    return
                }
                if Self.isNewer(release.version, than: self.currentVersion) {
                    self.presentUpdate(release)
                } else if !silent {
                    self.presentUpToDate(latest: release.version)
                }
            }
        }.resume()
    }

    // MARK: - 解析

    private struct Release {
        let version: String      // "0.6.4"（去掉 v 前缀）
        let tag: String
        let pageURL: String
        let dmgURL: String?
        let isPrerelease: Bool
    }

    private func pickRelease(from data: Data) -> Release? {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var best: Release?
        for item in list {
            if let draft = item["draft"] as? Bool, draft { continue }
            let pre = item["prerelease"] as? Bool ?? false
            if pre && !includePrerelease { continue }
            guard let tag = item["tag_name"] as? String else { continue }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            guard version.first?.isNumber == true else { continue }
            var dmg: String?
            for asset in item["assets"] as? [[String: Any]] ?? [] {
                if let name = asset["name"] as? String,
                   name.lowercased().hasSuffix(".dmg"),
                   let u = asset["browser_download_url"] as? String {
                    dmg = u
                    break
                }
            }
            let r = Release(version: version,
                            tag: tag,
                            pageURL: item["html_url"] as? String ?? "https://github.com/\(repo)/releases",
                            dmgURL: dmg,
                            isPrerelease: pre)
            if best == nil || Self.isNewer(version, than: best!.version) { best = r }
        }
        return best
    }

    /// 数字分段比较：0.10.0 > 0.9.9
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    // MARK: - UI

    private func presentUpdate(_ release: Release) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("A new version is available")
        var info = String(format: L("Current version %@, latest version %@."),
                          currentVersion, release.version)
        if release.isPrerelease { info += "\n" + L("This is a pre-release build.") }
        alert.informativeText = info
        alert.addButton(withTitle: release.dmgURL != nil ? L("Download and Install") : L("Open Release Page"))
        alert.addButton(withTitle: L("Later"))
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let dmg = release.dmgURL, let url = URL(string: dmg) {
                install(from: url, version: release.version)
            } else if let url = URL(string: release.pageURL) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func presentUpToDate(latest: String?) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("You're up to date")
        alert.informativeText = String(format: L("Current version %@ is the newest release."), currentVersion)
        alert.addButton(withTitle: L("OK"))
        alert.runModal()
    }

    private func presentError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("Couldn't check for updates")
        alert.informativeText = message
        alert.addButton(withTitle: L("OK"))
        alert.runModal()
    }
}

// MARK: - 下载并安装

extension UpdateChecker {

    /// 下载 DMG → 挂载 → 整个 .app 覆盖到 /Applications → 摘盘 → 重启。
    /// 0.6.5 起 app 不再沙盒，才有权限写 /Applications。
    func install(from dmgURL: URL, version: String) {
        guard !isInstalling else { return }
        isInstalling = true
        let panel = UpdateProgressPanel(text: L("Downloading update…"))
        let dl = UpdateDownloader(url: dmgURL)
        self.downloader = dl
        dl.start { fraction, text in
            DispatchQueue.main.async {
                panel.setProgress(fraction)
                panel.update(text)
            }
        } completion: { result in
            DispatchQueue.main.async {
                self.downloader = nil
                switch result {
                case .failure(let error):
                    panel.close()
                    self.isInstalling = false
                    self.installFailed(error.localizedDescription)
                case .success(let dmg):
                    panel.update(L("Installing…"))
                    DispatchQueue.global(qos: .userInitiated).async {
                        let outcome = Self.replaceApp(fromDMG: dmg)
                        try? FileManager.default.removeItem(at: dmg)
                        DispatchQueue.main.async {
                            self.isInstalling = false
                            panel.close()
                            switch outcome {
                            case .success:
                                let alert = NSAlert()
                                alert.messageText = String(format: L("Installed version %@"), version)
                                alert.informativeText = L("SnipSpot2 will restart now.")
                                alert.addButton(withTitle: L("Restart Now"))
                                alert.addButton(withTitle: L("Later"))
                                if alert.runModal() == .alertFirstButtonReturn {
                                    AppDelegate.relaunchApp()
                                }
                            case .failure(let message):
                                self.installFailed(message)
                            }
                        }
                    }
                }
            }
        }
    }

    private func installFailed(_ message: String) {
        isInstalling = false
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("Install failed")
        alert.informativeText = message + "\n" + L("You can still download the DMG and drag it to Applications manually.")
        alert.addButton(withTitle: L("OK"))
        alert.runModal()
    }

    private enum InstallResult {
        case success
        case failure(String)
    }

    private static func replaceApp(fromDMG dmg: URL) -> InstallResult {
        let fm = FileManager.default
        let mountPoint = fm.temporaryDirectory.appendingPathComponent("SnipSpot2-mnt-\(UUID().uuidString)")
        try? fm.createDirectory(at: mountPoint, withIntermediateDirectories: true)

        func sh(_ path: String, _ args: [String]) -> (Int32, String) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            do { try p.run() } catch { return (-1, error.localizedDescription) }
            p.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        }

        let attach = sh("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noverify",
                                            "-mountpoint", mountPoint.path, dmg.path])
        guard attach.0 == 0 else {
            try? fm.removeItem(at: mountPoint)
            return .failure(attach.1.isEmpty ? L("Couldn't mount the disk image") : attach.1)
        }
        defer {
            _ = sh("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"])
            try? fm.removeItem(at: mountPoint)
        }

        guard let items = try? fm.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil),
              let newApp = items.first(where: { $0.pathExtension == "app" }) else {
            return .failure(L("No app found in the disk image"))
        }

        // 应用显示名从 0.6.x 起是「一截」，目标路径必须跟着真实 bundle 名字走，
        // 否则会装出第二个 /Applications/SnipSpot2.app，老的那个还继续在跑。
        let dest = URL(fileURLWithPath: "/Applications")
            .appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        // ditto 覆盖式替换：保留权限位，比 rm + copy 少一个「删了没装成」的空窗
        let ditto = sh("/usr/bin/ditto", [newApp.path, dest.path])
        guard ditto.0 == 0 else {
            return .failure(ditto.1.isEmpty ? L("Couldn't copy the new version to Applications") : ditto.1)
        }
        // 下载来的包带 quarantine，不摘掉会被 Gatekeeper 拦成「已损坏」
        _ = sh("/usr/bin/xattr", ["-cr", dest.path])
        return .success
    }
}

/// 安装时的小浮窗：转圈 + 一行状态，别让用户以为点下去没反应
private final class UpdateProgressPanel {

    private let window: NSWindow
    private let label: NSTextField
    private let bar: NSProgressIndicator

    init(text: String) {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 96),
                         styleMask: [.titled], backing: .buffered, defer: false)
        w.title = L("SnipSpot2 Update")
        w.isReleasedWhenClosed = false
        w.level = .floating
        w.center()

        let spinner = NSProgressIndicator(frame: NSRect(x: 24, y: 44, width: 18, height: 18))
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.startAnimation(nil)
        w.contentView?.addSubview(spinner)

        bar = NSProgressIndicator(frame: NSRect(x: 50, y: 20, width: 226, height: 8))
        bar.style = .bar
        bar.isIndeterminate = true
        bar.controlSize = .small
        bar.startAnimation(nil)
        w.contentView?.addSubview(bar)

        label = NSTextField(labelWithString: text)
        label.frame = NSRect(x: 50, y: 42, width: 226, height: 20)
        label.font = .systemFont(ofSize: 13)
        w.contentView?.addSubview(label)

        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func update(_ text: String) { label.stringValue = text }

    func setProgress(_ fraction: Double) {
        if fraction > 0 {
            bar.isIndeterminate = false
            bar.doubleValue = fraction * 100
        }
    }

    func close() { window.close() }
}
