import Foundation

/// 只在自动化 / 手工验收时用的启动开关。正式使用不会传这些参数。
///
/// 命令行参数对 `UserDefaults` 来说只是字符串，`object(forKey:) as? Int` 读不出来，
/// 所以这里直接读 `ProcessInfo.arguments`，不经过偏好系统（应用是沙盒的，
/// 外部 `defaults write` 也写不进去）。
enum LaunchFlags {
    /// `--no-thumbnail-auto-dismiss`：预览小窗永不自动消失。
    /// 用来复现「两个预览同时在屏」的场景（避让、按屏重排都靠它才能验）。
    static let disablesThumbnailAutoDismiss = ProcessInfo.processInfo.arguments
        .contains("--no-thumbnail-auto-dismiss")
}
