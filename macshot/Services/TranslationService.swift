import Foundation
import NaturalLanguage
import Combine
import SwiftUI
@preconcurrency import Translation

enum TranslationProvider: String {
    case apple = "apple"
    case google = "google"
}

enum TranslationService {

    // MARK: - Provider

    static var provider: TranslationProvider {
        get {
            if let raw = UserDefaults.standard.string(forKey: "translationProvider"),
               let p = TranslationProvider(rawValue: raw) { return p }
            return .google  // Google by default — Apple requires language pack downloads
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "translationProvider") }
    }

    /// Whether Apple Translation is available on this system.
    static var appleTranslationAvailable: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }

    /// Cached Apple language availability — populated on first check,
    /// reused instantly for subsequent popover opens.
    private static var cachedAppleAvailability: [String: Bool]?

    // MARK: - Target language

    static var targetLanguage: String {
        get {
            if let saved = UserDefaults.standard.string(forKey: "translateTargetLang"), !saved.isEmpty {
                return saved
            }
            // 没设置过就跟着系统语言走：中文系统默认翻成简体中文，别默认成英文
            let systemLang = Locale.preferredLanguages.first ?? "en"
            return systemLang.hasPrefix("zh") ? "zh-CN" : "en"
        }
        set { UserDefaults.standard.set(newValue, forKey: "translateTargetLang") }
    }

    // MARK: - 自动判断方向 / 排版偏好

    /// 自动判断翻译方向：源文是中文就翻成英文，其它语言翻成中文。默认开。
    static var autoDirection: Bool {
        get {
            if UserDefaults.standard.object(forKey: "translateAutoDirection") == nil { return true }
            return UserDefaults.standard.bool(forKey: "translateAutoDirection")
        }
        set { UserDefaults.standard.set(newValue, forKey: "translateAutoDirection") }
    }

    /// 译文密度：0 贴合 / 1 普通 / 2 宽松。决定盖在原文上的字号占块高的比例。
    static var densityLevel: Int {
        get { UserDefaults.standard.object(forKey: "translateDensity") as? Int ?? 1 }
        set { UserDefaults.standard.set(newValue, forKey: "translateDensity") }
    }

    /// 字号系数（相对 OCR 块高度）。
    static var densityFactor: CGFloat {
        switch densityLevel {
        case 0: return 0.76
        case 2: return 0.52
        default: return 0.64
        }
    }

    /// 译文下方用小字保留原文。
    static var keepOriginal: Bool {
        get { UserDefaults.standard.bool(forKey: "translateKeepOriginal") }
        set { UserDefaults.standard.set(newValue, forKey: "translateKeepOriginal") }
    }

    /// 译文与原文的分隔符（渲染时按它拆成两段排版）。
    static let originalSeparator = "\u{001E}"

    /// 识别一段文字的主要语言。
    static func detectedLanguage(of text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        return recognizer.dominantLanguage?.rawValue
    }

    /// 这块文字该翻成什么语言：中文 → 英文；其它 → 中文。
    static func autoTarget(for text: String) -> String {
        let detected = detectedLanguage(of: text) ?? ""
        if detected.hasPrefix("zh") { return "en" }
        // 非中文原文一律翻成中文；用户明确存过中文变体就跟着走
        let saved = UserDefaults.standard.string(forKey: "translateTargetLang") ?? ""
        if saved.hasPrefix("zh") { return saved }
        if saved.isEmpty || saved == "en" {
            let sys = Locale.preferredLanguages.first ?? "en"
            return sys.hasPrefix("zh-Hant") ? "zh-TW" : "zh-CN"
        }
        return "zh-CN"
    }

    /// 逐块自动判断方向后翻译（每块可能翻成不同语言）。
    static func translateBatchAuto(
        texts: [String],
        completion: @escaping (Result<[String], Error>) -> Void
    ) {
        guard !texts.isEmpty else { completion(.success([])); return }
        // Apple 端按语言成对加载语言包，没法一块一块换方向，退回固定目标语言
        if #available(macOS 15.0, *), provider == .apple {
            translateBatch(texts: texts, targetLang: targetLanguage, completion: completion)
            return
        }
        var results = Array(repeating: "", count: texts.count)
        let group = DispatchGroup()
        var firstError: Error?
        let lock = NSLock()

        for (i, text) in texts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { results[i] = text; continue }
            let target = autoTarget(for: trimmed)
            group.enter()
            translateOneGoogle(text: trimmed, targetLang: target) { result in
                lock.lock()
                switch result {
                case .success(let translated): results[i] = translated
                case .failure(let error):
                    if firstError == nil { firstError = error }
                    results[i] = ""
                }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) {
            if let error = firstError { completion(.failure(error)) }
            else { completion(.success(results)) }
        }
    }

    static let availableLanguages: [(code: String, name: String)] = [
        ("en", "English"),
        ("es", "Spanish"),
        ("fr", "French"),
        ("de", "German"),
        ("it", "Italian"),
        ("pt", "Portuguese"),
        ("nl", "Dutch"),
        ("pl", "Polish"),
        ("ru", "Russian"),
        ("zh-CN", "Chinese (Simplified)"),
        ("zh-TW", "Chinese (Traditional)"),
        ("ja", "Japanese"),
        ("ko", "Korean"),
        ("ar", "Arabic"),
        ("tr", "Turkish"),
        ("sv", "Swedish"),
        ("da", "Danish"),
        ("fi", "Finnish"),
        ("nb", "Norwegian"),
        ("uk", "Ukrainian"),
        ("cs", "Czech"),
        ("ro", "Romanian"),
        ("hu", "Hungarian"),
        ("sk", "Slovak"),
        ("bg", "Bulgarian"),
        ("hr", "Croatian"),
        ("id", "Indonesian"),
        ("hi", "Hindi"),
        ("th", "Thai"),
        ("vi", "Vietnamese"),
    ]

    /// Check which languages are available for Apple Translation.
    /// Returns a dict of language code → installed status.
    @available(macOS 15.0, *)
    static func checkAppleLanguageAvailability(completion: @escaping ([String: Bool]) -> Void) {
        // Return cache immediately if available
        if let cached = cachedAppleAvailability {
            completion(cached)
            return
        }

        Task {
            let availability = LanguageAvailability()
            let allLocales = availableLanguages.map { (code: $0.code, locale: appleLocale(from: $0.code)) }

            // Find the first installed pair to get a known-installed "probe" language.
            // Then check all remaining languages against that probe — O(n) instead of O(n²).
            var installed: [String: Bool] = [:]
            var probeLocale: Locale.Language?
            var probeCode: String?

            // Quick scan: find any installed pair
            outerLoop: for (i, lang) in allLocales.enumerated() {
                for other in allLocales[(i+1)...] {
                    let status = await availability.status(from: lang.locale, to: other.locale)
                    if status == .installed {
                        installed[lang.code] = true
                        installed[other.code] = true
                        probeLocale = lang.locale
                        probeCode = lang.code
                        break outerLoop
                    }
                }
            }

            // Check remaining languages against the probe
            if let probe = probeLocale, let pc = probeCode {
                for lang in allLocales where installed[lang.code] != true {
                    // Check both directions since the probe→lang direction
                    // might not be valid but lang→probe could be
                    let toStatus = await availability.status(from: probe, to: lang.locale)
                    let fromStatus = await availability.status(from: lang.locale, to: probe)
                    installed[lang.code] = (toStatus == .installed || fromStatus == .installed)
                }
                // Ensure the probe itself is marked
                installed[pc] = true
            }

            // Any language not checked stays false
            for lang in allLocales where installed[lang.code] == nil {
                installed[lang.code] = false
            }

            await MainActor.run {
                // Only cache if we found at least one installed language.
                // If the Translation framework wasn't ready (e.g. right after
                // launch), all languages come back as not-installed — don't
                // cache that or the popover stays empty for the whole session.
                if installed.values.contains(true) {
                    cachedAppleAvailability = installed
                }
                completion(installed)
            }
        }
    }

    // MARK: - Translate a batch of strings (auto-detect source)

    /// Translates multiple strings using the selected provider.
    /// Calls completion on the main queue.
    static func translateBatch(
        texts: [String],
        targetLang: String,
        completion: @escaping (Result<[String], Error>) -> Void
    ) {
        guard !texts.isEmpty else {
            completion(.success([]))
            return
        }

        if #available(macOS 15.0, *), provider == .apple {
            translateBatchApple(texts: texts, targetLang: targetLang, completion: completion)
        } else {
            translateBatchGoogle(texts: texts, targetLang: targetLang, completion: completion)
        }
    }

    // MARK: - Google Translate (unofficial endpoint)

    private static func translateBatchGoogle(
        texts: [String],
        targetLang: String,
        completion: @escaping (Result<[String], Error>) -> Void
    ) {
        var results = Array(repeating: "", count: texts.count)
        let group = DispatchGroup()
        var firstError: Error?
        let lock = NSLock()

        for (i, text) in texts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                results[i] = text
                continue
            }
            group.enter()
            translateOneGoogle(text: trimmed, targetLang: targetLang) { result in
                lock.lock()
                switch result {
                case .success(let translated):
                    results[i] = translated
                case .failure(let error):
                    if firstError == nil { firstError = error }
                    results[i] = ""
                }
                lock.unlock()
                group.leave()
            }
        }

        group.notify(queue: .main) {
            if let error = firstError {
                completion(.failure(error))
            } else {
                completion(.success(results))
            }
        }
    }

    private static func translateOneGoogle(
        text: String,
        targetLang: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        // 三个端点依次兜底：官方 gtx 端点经常 429（实测直接回 HTML「Sorry...」），
        // 先走 dict-chrome-ex（更轻、不容易被限流），再退 gtx，最后退 MyMemory。
        // 记住上次成功的那个，下次直接用它，别每次都先撞一遍失败端点。
        let attempts: [(host: String, path: String, extra: [URLQueryItem], name: String)] = [
            ("clients5.google.com", "/translate_a/t",
             [URLQueryItem(name: "client", value: "dict-chrome-ex")], "clients5"),
            ("translate.googleapis.com", "/translate_a/single",
             [URLQueryItem(name: "client", value: "gtx"), URLQueryItem(name: "dt", value: "t")], "gtx"),
        ]
        let ordered = attempts.filter { $0.name == Self.preferredGoogleEndpoint }
            + attempts.filter { $0.name != Self.preferredGoogleEndpoint }

        func attemptGoogle(_ index: Int, firstError: Error?) {
            guard index < ordered.count else {
                requestMyMemory(text: text, targetLang: targetLang) { result in
                    switch result {
                    case .success:
                        Self.preferredGoogleEndpoint = "mymemory"
                        completion(result)
                    case .failure:
                        completion(firstError.map { .failure($0) } ?? result)
                    }
                }
                return
            }
            let attempt = ordered[index]
            requestGoogleEndpoint(
                host: attempt.host, path: attempt.path, extra: attempt.extra,
                text: text, targetLang: targetLang
            ) { result in
                switch result {
                case .success:
                    Self.preferredGoogleEndpoint = attempt.name
                    completion(result)
                case .failure(let error):
                    attemptGoogle(index + 1, firstError: firstError ?? error)
                }
            }
        }
        if Self.preferredGoogleEndpoint == "mymemory" {
            requestMyMemory(text: text, targetLang: targetLang) { result in
                if case .success = result { completion(result); return }
                attemptGoogle(0, firstError: nil)
            }
            return
        }
        attemptGoogle(0, firstError: nil)
    }

    /// 上次成功的翻译端点（进程内记忆，省掉每次都先撞 429）。
    private static var preferredGoogleEndpoint = "clients5"

    /// Google 的两种返回结构：`[[["译文","原文",...]],...]` 和 `[["译文","源语言"]]`。
    private static func requestGoogleEndpoint(
        host: String,
        path: String,
        extra: [URLQueryItem],
        text: String,
        targetLang: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = extra + [
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLang),
            URLQueryItem(name: "q", value: text),
        ]
        guard let url = components.url else {
            completion(.failure(TranslationError.badURL))
            return
        }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error { completion(.failure(error)); return }
            guard let data else { completion(.failure(TranslationError.noData)); return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard status == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
                let head = String(data: data.prefix(120), encoding: .utf8) ?? "<binary>"
                NSLog("SnipSpotTranslate: %@ status=%d head=%@", host, status, head)
                completion(.failure(TranslationError.parseError))
                return
            }
            var pieces: [String] = []
            if let outer = json.first as? [[Any]] {
                pieces = outer.compactMap { $0.first as? String }
            } else if let flat = json as? [[Any]] {
                pieces = flat.compactMap { $0.first as? String }
            }
            let translated = pieces.joined()
            guard !translated.isEmpty else {
                completion(.failure(TranslationError.emptyResult))
                return
            }
            completion(.success(translated))
        }.resume()
    }

    /// MyMemory 免费接口：国内可达，作为最后兜底。
    private static func requestMyMemory(
        text: String,
        targetLang: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let source = recognizer.dominantLanguage?.rawValue ?? "en"
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "\(source)|\(targetLang)"),
        ]
        guard let url = components.url else {
            completion(.failure(TranslationError.badURL))
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error { completion(.failure(error)); return }
            guard let data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let responseData = root["responseData"] as? [String: Any],
                  let translated = responseData["translatedText"] as? String,
                  !translated.isEmpty else {
                completion(.failure(TranslationError.parseError))
                return
            }
            completion(.success(translated))
        }.resume()
    }

    // MARK: - Apple Translation (macOS 15.0+ via SwiftUI bridge)

    @available(macOS 15.0, *)
    private static func translateBatchApple(
        texts: [String],
        targetLang: String,
        completion: @escaping (Result<[String], Error>) -> Void
    ) {
        let target = appleLocale(from: targetLang)

        // Auto-detect source language to avoid Apple's "Choose Language" dialog
        let combined = texts.joined(separator: " ")
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(combined)

        guard let detected = recognizer.dominantLanguage else {
            // Can't detect language (single word, ambiguous text). Report on the
            // main thread — this is invoked from a background OCR queue and the
            // completion handler mutates overlay UI (the success path below also
            // hops to main).
            DispatchQueue.main.async {
                completion(.failure(TranslationError.appleTranslation("Could not detect source language. Try selecting more text.")))
            }
            return
        }

        let source = Locale.Language(identifier: detected.rawValue)
        let config = TranslationSession.Configuration(source: source, target: target)
        // Must dispatch to main — TranslationBridge adds a SwiftUI view which requires main thread
        DispatchQueue.main.async {
            TranslationBridge.shared.translate(texts: texts, configuration: config, completion: completion)
        }
    }

    /// Map our language codes to Apple's Locale.Language.
    @available(macOS 15.0, *)
    private static func appleLocale(from code: String) -> Locale.Language {
        switch code {
        case "zh-CN": return Locale.Language(identifier: "zh-Hans")
        case "zh-TW": return Locale.Language(identifier: "zh-Hant")
        case "nb":    return Locale.Language(identifier: "no")
        default:      return Locale.Language(identifier: code)
        }
    }
}

// MARK: - SwiftUI bridge for Apple Translation

/// Uses a hidden SwiftUI view with .translationTask() to obtain a TranslationSession.
/// This is the supported way to use the Translation framework from AppKit.
@available(macOS 15.0, *)
@MainActor
final class TranslationBridge: ObservableObject {
    static let shared = TranslationBridge()

    @Published var config: TranslationSession.Configuration?
    private var hostingView: NSView?
    private var pendingTexts: [String] = []
    private var pendingCompletion: ((Result<[String], Error>) -> Void)?

    private var translationID: UUID?

    func translate(
        texts: [String],
        configuration: TranslationSession.Configuration,
        completion: @escaping (Result<[String], Error>) -> Void
    ) {
        // Cancel any in-flight translation before starting a new one
        if pendingCompletion != nil {
            cleanup()
        }

        let thisID = UUID()
        translationID = thisID
        pendingTexts = texts
        pendingCompletion = completion

        // Create hidden SwiftUI view and attach to a window
        let view = TranslationBridgeView(bridge: self)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: -1, y: -1, width: 1, height: 1)
        if let window = NSApp.windows.first(where: { $0.contentView != nil }) {
            window.contentView?.addSubview(hosting)
        }
        hostingView = hosting

        // Setting config triggers .translationTask
        config = configuration

        // Timeout: if session doesn't respond in 10s, report error
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self = self, self.translationID == thisID, self.pendingCompletion != nil else { return }
            let completion = self.pendingCompletion
            self.cleanup()
            completion?(.failure(TranslationError.appleTranslation("Apple Translation timed out. The language pack may need to be downloaded in System Settings.")))
        }
    }

    fileprivate func sessionReady(_ session: TranslationSession) {
        // Ignore stale sessions from cancelled translations
        guard pendingCompletion != nil else { return }
        let texts = pendingTexts
        let completion = pendingCompletion
        let activeID = translationID
        Task {
            do {
                var results = Array(repeating: "", count: texts.count)
                for (i, text) in texts.enumerated() {
                    // Bail if a new translation was started while we're iterating
                    let stillActive = await MainActor.run { self.translationID == activeID }
                    guard stillActive else { return }
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        results[i] = text
                        continue
                    }
                    let response = try await session.translate(trimmed)
                    results[i] = response.targetText
                }
                await MainActor.run {
                    guard self.translationID == activeID else { return }
                    self.cleanup()
                    completion?(.success(results))
                }
            } catch {
                await MainActor.run {
                    guard self.translationID == activeID else { return }
                    self.cleanup()
                    let desc = error.localizedDescription
                    let msg = "Apple Translation failed: \(desc). You can switch to Google Translate in Settings."
                    completion?(.failure(TranslationError.appleTranslation(msg)))
                }
            }
        }
    }

    private func cleanup() {
        hostingView?.removeFromSuperview()
        hostingView = nil
        pendingTexts = []
        pendingCompletion = nil
        config = nil
    }
}

@available(macOS 15.0, *)
private struct TranslationBridgeView: View {
    @ObservedObject var bridge: TranslationBridge

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(bridge.config) { session in
                await MainActor.run {
                    bridge.sessionReady(session)
                }
            }
    }
}

enum TranslationError: LocalizedError {
    case badURL, noData, parseError, emptyResult
    case appleTranslation(String)
    var errorDescription: String? {
        switch self {
        case .badURL:      return "Invalid translation URL"
        case .noData:      return "No response from translation service"
        case .parseError:  return "Could not parse translation response"
        case .emptyResult: return "Translation returned empty result"
        case .appleTranslation(let msg): return msg
        }
    }
}
