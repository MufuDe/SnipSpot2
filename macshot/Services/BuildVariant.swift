import Foundation

enum BuildVariant {
    /// 用户看到的 App 名 —— 从 Info.plist 的 CFBundleName 取（现在叫「一截」），
    /// 不要写死 SnipSpot2：可执行文件名才是 SnipSpot2，那是内部实现，不是品牌。
    private static var baseName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "一截"
    }

    #if OFFLINE
    static let isOffline = true
    static var displayName: String { baseName + " Offline" }
    #else
    static let isOffline = false
    static var displayName: String { baseName }
    #endif
}
