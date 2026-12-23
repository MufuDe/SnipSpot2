import Cocoa

/// 0.6.5 去掉了沙盒。沙盒版的偏好和历史都在
/// `~/Library/Containers/io.github.mufude.snipspot2/Data/Library/…` 里，
/// 非沙盒版读的是 `~/Library/Preferences/…` 和 `~/Library/Application Support/…`，
/// 这里在启动最早期把老数据搬一次，用户设置和截图历史不会凭空消失。
enum SandboxMigration {

    private static let doneKey = "didMigrateFromSandboxContainer"

    static func runIfNeeded() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: doneKey) else { return }
        let home = NSHomeDirectory()
        let oldRoot = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Containers/io.github.mufude.snipspot2/Data/Library")
        guard FileManager.default.fileExists(atPath: oldRoot.path) else {
            d.set(true, forKey: doneKey)
            return
        }
        migratePreferences(from: oldRoot)
        migrateHistory(from: oldRoot)
        d.set(true, forKey: doneKey)
    }

    /// 只补标准域里还没有的 key，避免覆盖非沙盒版已经改过的值
    private static func migratePreferences(from oldRoot: URL) {
        let plist = oldRoot.appendingPathComponent("Preferences/io.github.mufude.snipspot2.plist")
        guard let dict = NSDictionary(contentsOf: plist) as? [String: Any] else { return }
        let standard = UserDefaults.standard
        for (key, value) in dict {
            if standard.object(forKey: key) == nil {
                standard.set(value, forKey: key)
            }
        }
    }

    private static func migrateHistory(from oldRoot: URL) {
        let src = oldRoot.appendingPathComponent("Application Support/com.sw33tlie.macshot/history")
        guard FileManager.default.fileExists(atPath: src.path) else { return }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dst = support.appendingPathComponent("com.sw33tlie.macshot/history")
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil) else { return }
        try? fm.createDirectory(at: dst, withIntermediateDirectories: true)
        for entry in entries {
            let target = dst.appendingPathComponent(entry.lastPathComponent)
            // 不覆盖已有条目：非沙盒版可能已经存了更新的东西
            if !fm.fileExists(atPath: target.path) {
                try? fm.copyItem(at: entry, to: target)
            }
        }
    }
}
