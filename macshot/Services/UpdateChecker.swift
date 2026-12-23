import Cocoa

/// 从 GitHub Releases 查新版 —— 我们 fork 之后不再走 Sparkle（SUFeedURL 已清空），
/// 「自动检查更新」这两项以前只是往 UserDefaults 写了个没人读的开关，这里把它接上。
final class UpdateChecker {

    static let shared = UpdateChecker()

    private let repo = "MufuDe/SnipSpot2"
    private let lastCheckKey = "lastUpdateCheckAt"
    private let dayInterval: TimeInterval = 24 * 60 * 60
    private var isChecking = false

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// 设置里「自动检查更新」，默认开
    var autoCheckEnabled: Bool {
        (UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") as? Bool) ?? true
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
           Date().timeIntervalSince(last) < dayInterval {
            return
        }
        check(silent: true)
    }

    /// 手动检查（菜单 / 设置里刚打开开关）
    func check(silent: Bool) {
        guard !isChecking else { return }
        isChecking = true
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=30") else {
            isChecking = false
            return
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            guard let self else { return }
            DispatchQueue.main.async {
                self.isChecking = false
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
        alert.addButton(withTitle: release.dmgURL != nil ? L("Download") : L("Open Release Page"))
        alert.addButton(withTitle: L("Release Notes"))
        alert.addButton(withTitle: L("Later"))
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let dmg = release.dmgURL, let url = URL(string: dmg) {
                NSWorkspace.shared.open(url)
            } else if let url = URL(string: release.pageURL) {
                NSWorkspace.shared.open(url)
            }
        } else if response == .alertSecondButtonReturn, let url = URL(string: release.pageURL) {
            NSWorkspace.shared.open(url)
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
