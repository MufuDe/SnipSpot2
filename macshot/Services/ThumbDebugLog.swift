import Foundation

/// 浮窗（浮动缩略图）的排障探针。
///
/// 只在启动时带 `SNIPSPOT_THUMB_LOG=1` 的情况下生效，写入 `/tmp/snipspot_thumb.log`；
/// 正常启动不碰磁盘、不产生任何文件，所以可以长期留在代码里。
///
/// 用途：浮窗的「出现 / 悬停暂停 / 恢复计时 / 消失」是一条异步链路，
/// 出问题时光看界面分不清是计时没到还是被反复取消重排，打时间戳最省事
/// （0.6.70 就是靠它证明「3 秒设定 → 3.2 秒触发」的）。
enum ThumbDebugLog {
    private static let path = "/tmp/snipspot_thumb.log"

    static let isEnabled = ProcessInfo.processInfo.environment["SNIPSPOT_THUMB_LOG"] != nil

    static func log(_ message: @autoclosure () -> String) {
        guard isEnabled else { return }
        let line = String(format: "%.3f %@\n", Date().timeIntervalSince1970, message())
        guard let data = line.data(using: .utf8) else { return }
        let url = URL(fileURLWithPath: path)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}
