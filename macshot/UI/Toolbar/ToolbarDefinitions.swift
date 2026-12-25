import Cocoa

extension Notification.Name {
    static let toolbarColorsDidChange = Notification.Name("toolbarColorsDidChange")
}

// Toolbar buttons drawn directly in the OverlayView (not a separate window).
// This avoids window-level z-order issues and matches Flameshot's look.

enum ToolbarButtonAction {
    case tool(AnnotationTool)
    case color
    /// 工具条上的常驻色点：index 是调色板里的下标（0 起），点一下直接换色。
    case paletteColor(Int)
    case sizeDisplay
    case undo
    case redo
    case copy
    case save
    case pin
    case ocr
    case autoRedact
    case beautify
    case beautifyStyle
    case cancel
    case moveSelection
    /// 移动截图内容（选区不动，画面内容跟着手走）
    case moveScreenshot
    case adjustSelection
    case delayCapture
    case upload
    case share
    case removeBackground
    case invertColors
    case loupe
    case translate
    /// 四点透视校正：选区上落四个角点，把梯形拉直
    case fourPointCorrect
    case record  // enters recording mode (shows recording toolbar)
    case startRecord  // actually starts recording
    case stopRecord
    case mouseHighlight
    case systemAudio
    case micAudio
    case detach
    case scrollCapture
    case addCapture  // editor only: capture a new region and append to the canvas
    case showKeystrokes
    case webcam
    case recordSettings  // recording mode: open format/FPS/when-done popover
    case effects  // image effects (CIFilter adjustments + presets)
    /// 横排工具条上的「更多操作」：控制右侧竖排工具条的显示 / 隐藏
    case toggleRightToolbar
}

struct ToolbarButton {
    let action: ToolbarButtonAction
    let sfSymbol: String?
    var tooltip: String
    var isSelected: Bool = false
    var tintColor: NSColor = ToolbarLayout.iconColor
    var selectedTintColor: NSColor? = nil  // optional status tint that remains visible while selected
    var bgColor: NSColor? = nil  // for color swatches
    var badgeText: String? = nil  // 色块右下角的小数字（1–9，对应键盘选色）
    var hasContextMenu: Bool = false  // draw small corner triangle to indicate right-click options
    /// 变灰、点不动（例如画面已经挪过，再「移动选区」就对不上了）
    var isDisabled: Bool = false
    /// 分隔条（一条细线），用来把工具条上的不同分组隔开。占据一个窄槽位，不可点击。
    var isDivider: Bool = false
}

enum ToolbarCustomAction: Int {
    #if !OFFLINE
    case upload = 1001
    #endif
    case pin = 1002
    case ocr = 1003
    case beautify = 1004
    case removeBackground = 1005
    case autoRedact = 1006
    case reserved1007 = 1007
    case translate = 1008
    case record = 1009
    case scrollCapture = 1010
    case invertColors = 1011
    case share = 1012
    case effects = 1013

    static var allKnownActions: [ToolbarCustomAction] {
        var actions: [ToolbarCustomAction] = []
        #if !OFFLINE
        actions.append(.upload)
        #endif
        actions.append(contentsOf: [
            .pin, .ocr, .beautify, .removeBackground, .autoRedact, .reserved1007,
            .translate, .record, .scrollCapture, .invertColors, .share, .effects,
        ])
        return actions
    }

    /// 图像处理类动作：现在挂在右侧竖排工具条底部（以前在横排工具条的尾巴上）
    static var bottomToolbarActions: [ToolbarCustomAction] {
        []
    }

    static var rightToolbarActions: [ToolbarCustomAction] {
        var actions: [ToolbarCustomAction] = [.share]
        #if !OFFLINE
        actions.append(.upload)
        #endif
        actions.append(contentsOf: [.ocr, .translate, .scrollCapture, .record])
        // 竖排工具条底部单独一组：反转颜色 / 调整 / 美化 / 移除背景
        actions.append(contentsOf: [.invertColors, .effects, .beautify, .removeBackground])
        return actions
    }

    static var bottomSettingsActions: [ToolbarCustomAction] {
        bottomToolbarActions
    }

    static var rightSettingsActions: [ToolbarCustomAction] {
        var actions: [ToolbarCustomAction] = []
        #if !OFFLINE
        actions.append(.upload)
        #endif
        actions.append(contentsOf: [
            .ocr, .autoRedact, .translate, .record, .scrollCapture, .share,
            .invertColors, .effects, .beautify, .removeBackground,
        ])
        return actions
    }

    var settingsLabel: String {
        switch self {
        #if !OFFLINE
        case .upload: return L("Upload")
        #endif
        case .pin: return L("Pin (floating window)")
        case .ocr: return L("OCR & QR")
        case .beautify: return L("Beautify")
        case .removeBackground: return L("Remove Background")
        case .autoRedact: return L("Auto-Redact sensitive data")
        case .reserved1007: return ""
        case .translate: return L("Translate")
        case .record: return L("Record screen")
        case .scrollCapture: return L("Scroll Capture")
        case .invertColors: return L("Invert Colors")
        case .share: return L("Share")
        case .effects: return L("Adjust (Image Effects)")
        }
    }

    func makeToolbarButton(
        beautifyEnabled: Bool = false,
        translateEnabled: Bool = false,
        effectsActive: Bool = false,
        isRecording: Bool = false,
        isEditorMode: Bool = false
    ) -> ToolbarButton? {
        switch self {
        #if !OFFLINE
        case .upload:
            var button = ToolbarButton(action: .upload, sfSymbol: "icloud.and.arrow.up", tooltip: L("Upload"))
            button.hasContextMenu = true
            return button
        #endif
        case .pin:
            return ToolbarButton(action: .pin, sfSymbol: "pin.fill", tooltip: L("Pin"))
        case .ocr:
            return ToolbarButton(action: .ocr, sfSymbol: "doc.text.viewfinder", tooltip: L("OCR & QR"))
        case .beautify:
            var button = ToolbarButton(action: .beautify, sfSymbol: "sparkles", tooltip: L("Beautify"))
            if beautifyEnabled {
                let enabledColor = NSColor(calibratedRed: 1.0, green: 0.8, blue: 0.2, alpha: 1.0)
                button.tintColor = enabledColor
                button.selectedTintColor = enabledColor
            }
            return button
        case .removeBackground:
            if #available(macOS 14.0, *) {
                return ToolbarButton(
                    action: .removeBackground,
                    sfSymbol: "person.crop.circle.dashed",
                    tooltip: L("Remove Background")
                )
            }
            return nil
        case .autoRedact, .reserved1007:
            return nil
        case .translate:
            var button = ToolbarButton(action: .translate, sfSymbol: "translate", tooltip: L("Translate"))
            button.isSelected = translateEnabled
            button.hasContextMenu = true
            return button
        case .record:
            guard !isEditorMode else { return nil }
            var button = ToolbarButton(action: .record, sfSymbol: "video.fill", tooltip: L("Record"))
            button.tintColor = ToolbarLayout.iconColor
            return button
        case .scrollCapture:
            guard !isRecording && !isEditorMode else { return nil }
            return ToolbarButton(action: .scrollCapture, sfSymbol: "scroll", tooltip: L("Scroll Capture"))
        case .invertColors:
            return ToolbarButton(
                action: .invertColors,
                sfSymbol: "circle.righthalf.filled.inverse",
                tooltip: L("Invert Colors")
            )
        case .share:
            return ToolbarButton(action: .share, sfSymbol: "square.and.arrow.up", tooltip: L("Share"))
        case .effects:
            var button = ToolbarButton(action: .effects, sfSymbol: "slider.horizontal.3", tooltip: L("Adjust"))
            if effectsActive {
                button.tintColor = NSColor(calibratedRed: 1.0, green: 0.8, blue: 0.2, alpha: 1.0)
            }
            return button
        }
    }
}

enum ToolbarActionPreferences {
    static let enabledDefaultsKey = "enabledActions"
    static let knownDefaultsKey = "knownActionTags"

    static var allKnownRawValues: [Int] {
        ToolbarCustomAction.allKnownActions.map(\.rawValue)
    }

    static var defaultEnabledRawValues: [Int] {
        allKnownRawValues
    }

    static func enabledRawValuesAfterMigration() -> [Int]? {
        var enabledActions = UserDefaults.standard.array(forKey: enabledDefaultsKey) as? [Int]
        let knownActionTags = UserDefaults.standard.array(forKey: knownDefaultsKey) as? [Int]
        let newTags = allKnownRawValues.filter { !(knownActionTags ?? []).contains($0) }

        if !newTags.isEmpty {
            if enabledActions == nil {
                enabledActions = allKnownRawValues
            } else if knownActionTags == nil {
                // Upgrading from a version before knownActionTags tracking was added.
            } else {
                enabledActions = enabledActions! + newTags
            }
            UserDefaults.standard.set(enabledActions, forKey: enabledDefaultsKey)
            UserDefaults.standard.set(allKnownRawValues, forKey: knownDefaultsKey)
        }

        return enabledActions
    }

    static func isEnabled(_ action: ToolbarCustomAction, in enabledActions: [Int]?) -> Bool {
        enabledActions == nil || enabledActions!.contains(action.rawValue)
    }
}

/// Toolbar, popover and HUD color scheme (Settings > Appearance > Toolbar appearance).
/// A missing default stays dark so existing installs keep their look.
enum HUDAppearance: String, CaseIterable {
    case dark
    case light
    case system

    static let defaultsKey = "hudAppearance"

    static var current: HUDAppearance {
        HUDAppearance(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .dark
    }

    var settingsTitle: String {
        switch self {
        case .dark: return L("Dark")
        case .light: return L("Light")
        case .system: return L("Follow System")
        }
    }

    /// Dark and light are fixed. System picks between them from the supplied appearance.
    func resolved(using appearance: NSAppearance) -> HUDAppearance {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system:
            return appearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua ? .light : .dark
        }
    }

    /// Dark or light. Only `.system` reads the app's effective appearance, so the
    /// fixed modes never touch `NSApp` (nil in headless tests).
    var resolved: HUDAppearance {
        guard self == .system, let app = NSApp else { return self == .light ? .light : .dark }
        return resolved(using: app.effectiveAppearance)
    }
}

/// Posts `.toolbarColorsDidChange` when the system switches between light and
/// dark while the toolbar follows it, so open chrome repaints. Observes
/// `NSApp.effectiveAppearance` with KVO; the token is released with the owner.
final class HUDSystemAppearanceObserver {
    private var observation: NSKeyValueObservation?
    private var systemIsLight: Bool

    init(application: NSApplication) {
        systemIsLight = HUDAppearance.system.resolved(using: application.effectiveAppearance) == .light
        observation = application.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in
                self?.systemAppearanceMayHaveChanged()
            }
        }
    }

    private func systemAppearanceMayHaveChanged() {
        guard let app = NSApp else { return }
        let isLight = HUDAppearance.system.resolved(using: app.effectiveAppearance) == .light
        guard isLight != systemIsLight else { return }
        systemIsLight = isLight
        guard HUDAppearance.current == .system else { return }
        NotificationCenter.default.post(name: .toolbarColorsDidChange, object: nil)
    }
}

class ToolbarLayout {

    // Default theme colors (Flameshot purple style)
    static let defaultAccentColor = NSColor(calibratedRed: 0.55, green: 0.30, blue: 0.85, alpha: 1.0)
    static let defaultIconColor = NSColor.white
    static let defaultBgColor = NSColor(white: 0.12, alpha: 1.0)
    /// Fixed light HUD. Stored theme colors stay put, so a saved dark theme is still there in Dark mode.
    static let lightBgColor = NSColor(white: 0.96, alpha: 1.0)
    static let lightIconColor = NSColor(white: 0.15, alpha: 1.0)

    // User-customizable colors — read from UserDefaults with defaults matching the original look.
    // Settings wells read the stored colors. Chrome reads `iconColor` / `bgColor`, which apply the HUD appearance.
    static var accentColor: NSColor {
        if let data = UserDefaults.standard.data(forKey: "toolbarAccentColor"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return color
        }
        return defaultAccentColor
    }
    static var storedIconColor: NSColor {
        if let data = UserDefaults.standard.data(forKey: "toolbarIconColor"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return color
        }
        return defaultIconColor
    }
    static var storedBgColor: NSColor {
        if let data = UserDefaults.standard.data(forKey: "toolbarBgColor"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return color
        }
        return defaultBgColor
    }

    /// Colors chrome should paint for the current setting and a specific system appearance.
    static func colors(using systemAppearance: NSAppearance) -> (background: NSColor, icon: NSColor) {
        palette(for: HUDAppearance.current.resolved(using: systemAppearance))
    }

    private static func palette(for resolved: HUDAppearance) -> (background: NSColor, icon: NSColor) {
        switch resolved {
        case .light:
            return (lightBgColor, lightIconColor)
        case .dark, .system:
            return (storedBgColor, storedIconColor)
        }
    }

    /// True while the fixed light palette is in effect (Light, or Follow System in light mode).
    /// Chrome that keeps hardcoded dark-palette details uses this to switch only in light mode,
    /// so the dark look stays exactly as it was.
    static var usesLightPalette: Bool { HUDAppearance.current.resolved == .light }

    static var iconColor: NSColor { palette(for: HUDAppearance.current.resolved).icon }
    static var bgColor: NSColor { palette(for: HUDAppearance.current.resolved).background }
    static var handleColor: NSColor { accentColor }
    static let cornerRadius: CGFloat = 6

    /// Save accent color to UserDefaults.
    static func saveAccentColor(_ color: NSColor) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: false) {
            UserDefaults.standard.set(data, forKey: "toolbarAccentColor")
        }
    }

    /// Save icon color to UserDefaults.
    static func saveIconColor(_ color: NSColor) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: false) {
            UserDefaults.standard.set(data, forKey: "toolbarIconColor")
        }
    }

    /// Appearance matching a toolbar background. Dark background → `.darkAqua`, light background → `.aqua`.
    static func appearance(matching color: NSColor) -> NSAppearance? {
        let color = color.usingColorSpace(.deviceRGB) ?? color
        var brightness: CGFloat = 0
        color.getHue(nil, saturation: nil, brightness: &brightness, alpha: nil)
        return NSAppearance(named: brightness > 0.5 ? .aqua : .darkAqua)
    }

    /// Appearance matching the effective toolbar background brightness.
    static var appearance: NSAppearance? {
        appearance(matching: bgColor)
    }

    /// Save background color to UserDefaults.
    static func saveBgColor(_ color: NSColor) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: false) {
            UserDefaults.standard.set(data, forKey: "toolbarBgColor")
        }
    }

    /// Reset all colors to defaults.
    static func resetColors() {
        UserDefaults.standard.removeObject(forKey: "toolbarAccentColor")
        UserDefaults.standard.removeObject(forKey: "toolbarIconColor")
        UserDefaults.standard.removeObject(forKey: "toolbarBgColor")
    }

    // Bottom toolbar items (drawing tools + colors + undo/redo + processing actions)
    static func bottomButtons(
        selectedTool: AnnotationTool?, selectedColor: NSColor, beautifyEnabled: Bool = false,
        beautifyStyleIndex: Int = 0, hasAnnotations: Bool = false, isRecording: Bool = false,
        effectsActive: Bool = false, isEditorMode: Bool = false
    ) -> [ToolbarButton] {
        // Hide the bottom bar entirely while recording
        if isRecording { return [] }

        var buttons: [ToolbarButton] = []

        // ── 输出 / 会话操作组（从右侧竖排工具条搬过来的那五个）──
        // 取消、移动选区在编辑窗口里没有意义，按原逻辑不出现。
        if !isEditorMode {
            buttons.append(
                ToolbarButton(action: .cancel, sfSymbol: "xmark", tooltip: L("Cancel")))
            buttons.append(
                ToolbarButton(
                    action: .moveSelection, sfSymbol: "arrow.up.and.down.and.arrow.left.and.right",
                    tooltip: L("Move Selection")))
            // 移动截图：框不动、画面内容动（四点校正之后主要用这个）
            buttons.append(
                ToolbarButton(
                    action: .moveScreenshot, sfSymbol: "_custom.moveblock",
                    tooltip: L("Move Screenshot")))
        }
        buttons.append(
            ToolbarButton(action: .copy, sfSymbol: "doc.on.doc", tooltip: L("Copy")))
        var saveBtn = ToolbarButton(
            action: .save, sfSymbol: "square.and.arrow.down.fill",
            tooltip: ToolbarLayout.saveTooltip
        )
        saveBtn.hasContextMenu = true
        buttons.append(saveBtn)
        buttons.append(ToolbarButton(action: .pin, sfSymbol: "pin.fill", tooltip: L("Pin")))
        // 竖条：把「输出操作」和「标注工具」分开
        buttons.append(ToolbarButton.divider())

        // Get enabled tools from UserDefaults — migrate: only add tools that are brand-new.
        // Track introduced tools in `knownToolRawValues` so user-disabled tools are never re-enabled.
        let allKnownToolRawValues = AnnotationTool.allCases
            .filter { $0 != .translateOverlay }
            .map { $0.rawValue }
        var enabledRawValues = UserDefaults.standard.array(forKey: "enabledTools") as? [Int]
        let knownToolRawValues = UserDefaults.standard.array(forKey: "knownToolRawValues") as? [Int]
        let newToolRaws = allKnownToolRawValues.filter { !(knownToolRawValues ?? []).contains($0) }
        if !newToolRaws.isEmpty {
            if enabledRawValues == nil {
                // Fresh install: enable everything.
                enabledRawValues = allKnownToolRawValues
            } else if knownToolRawValues == nil {
                // Upgrading from a version before knownToolRawValues tracking was added.
                // Respect the existing enabledTools as-is; just mark all current tools as known.
            } else {
                // Normal upgrade: new tools introduced — add them enabled by default.
                enabledRawValues = (enabledRawValues! + newToolRaws)
            }
            UserDefaults.standard.set(enabledRawValues, forKey: "enabledTools")
            UserDefaults.standard.set(allKnownToolRawValues, forKey: "knownToolRawValues")
        }

        let tools: [(AnnotationTool, String, String)] = [
            (.select, "cursorarrow", L("Select & Move")),
            (.pencil, "scribble", L("Pencil (Draw)")),
            (.line, "line.diagonal", L("Line")),
            (.arrow, "arrow.up.right", L("Arrow")),
            (.rectangle, "rectangle", L("Rectangle")),
            (.ellipse, "oval", L("Ellipse")),
            (.marker, {
                if #available(macOS 14.0, *) { return "highlighter" }
                return "paintbrush.pointed.fill"
            }(), L("Marker")),
            (.text, "_custom.text", L("Text")),
            (.number, "1.circle.fill", L("Number")),
            (.pixelate, "_custom.checkerboard", L("Censor (Pixelate / Blur / Solid)")),
            (.loupe, "magnifyingglass", L("Magnify (Loupe)")),
        ]

        for (tool, symbol, tip) in tools {
            // Skip if disabled
            if let enabledRawValues = enabledRawValues, !enabledRawValues.contains(tool.rawValue) {
                continue
            }
            var btn = ToolbarButton(action: .tool(tool), sfSymbol: symbol, tooltip: tip)
            btn.isSelected = (tool == selectedTool)
            switch tool {
            case .pencil, .line, .arrow, .rectangle, .ellipse, .marker, .number, .loupe:
                break  // options shown in the tool options row, not via right-click
            default:
                break
            }
            buttons.append(btn)
        }

        // Undo / Redo
        buttons.append(
            ToolbarButton(
                action: .undo, sfSymbol: "arrow.uturn.backward", tooltip: L("Undo")))
        buttons.append(
            ToolbarButton(
                action: .redo, sfSymbol: "arrow.uturn.forward", tooltip: L("Redo")))

        let enabledActions = ToolbarActionPreferences.enabledRawValuesAfterMigration()
        for action in ToolbarCustomAction.bottomToolbarActions {
            guard ToolbarActionPreferences.isEnabled(action, in: enabledActions) else { continue }
            if let button = action.makeToolbarButton(
                beautifyEnabled: beautifyEnabled,
                effectsActive: effectsActive,
                isRecording: isRecording
            ) {
                buttons.append(button)
            }
        }

        // 末尾「更多操作」：控制右侧竖排工具条的显示 / 隐藏（默认隐藏）
        if !isEditorMode {
            buttons.append(ToolbarButton.divider())
            var moreBtn = ToolbarButton(
                action: .toggleRightToolbar, sfSymbol: "ellipsis.circle",
                tooltip: L("More Actions"))
            moreBtn.isSelected = rightToolbarVisible
            buttons.append(moreBtn)
        }

        return buttons
    }

    /// 右侧竖排工具条是否展开（默认收起，靠横排的「更多操作」唤出）。
    static var rightToolbarVisible: Bool {
        get { UserDefaults.standard.object(forKey: "rightToolbarVisible") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "rightToolbarVisible") }
    }

    /// 保存按钮的提示文案，横排工具条和其他地方共用。
    static var saveTooltip: String {
        switch SaveActionPreference.current {
        case .saveToFolder:
            // 还没选过目录时别写「存储到 Pictures」——那是 displayPath 的回落值，不是用户的目录。
            guard SaveDirectoryAccess.hasConfiguredDirectory else { return L("Ask where to save") }
            return "\(L("Save to")) \(URL(fileURLWithPath: SaveDirectoryAccess.displayPath).lastPathComponent)"
        case .askWhereToSave:
            return L("Ask where to save")
        }
    }

    // Right toolbar items (output actions + cancel + delay)
    static func rightButtons(
        beautifyEnabled: Bool = false, beautifyStyleIndex: Int = 0, hasAnnotations: Bool = false,
        translateEnabled: Bool = false, isRecording: Bool = false,
        isEditorMode: Bool = false
    ) -> [ToolbarButton] {
        var buttons: [ToolbarButton] = []

        // Recording setup mode — show start button + toggles, then return early
        if isRecording {
            var startBtn = ToolbarButton(
                action: .startRecord, sfSymbol: "record.circle", tooltip: L("Start Recording"))
            startBtn.tintColor = .systemRed
            buttons.append(startBtn)

            // Stop/cancel button to exit recording mode without starting
            buttons.append(
                ToolbarButton(action: .stopRecord, sfSymbol: "xmark", tooltip: L("Cancel Recording")))

            let mouseHighlightOn = UserDefaults.standard.bool(forKey: "recordMouseHighlight")
            var mouseBtn = ToolbarButton(
                action: .mouseHighlight, sfSymbol: "cursorarrow.click.2", tooltip: L("Highlight Mouse Clicks"))
            mouseBtn.isSelected = mouseHighlightOn
            buttons.append(mouseBtn)

            let keystrokesOn = UserDefaults.standard.bool(forKey: "recordKeystroke")
            var keystrokeBtn = ToolbarButton(
                action: .showKeystrokes, sfSymbol: "keyboard", tooltip: L("Show Keystrokes"))
            keystrokeBtn.isSelected = keystrokesOn
            keystrokeBtn.hasContextMenu = true
            buttons.append(keystrokeBtn)

            let audioOn = UserDefaults.standard.bool(forKey: "recordSystemAudio")
            var audioBtn = ToolbarButton(
                action: .systemAudio, sfSymbol: audioOn ? "speaker.wave.2.fill" : "speaker.slash",
                tooltip: L("Record System Audio"))
            audioBtn.isSelected = audioOn
            buttons.append(audioBtn)

            let micOn = UserDefaults.standard.bool(forKey: "recordMicAudio")
            var micBtn = ToolbarButton(
                action: .micAudio, sfSymbol: micOn ? "mic.fill" : "mic.slash", tooltip: L("Record Microphone"))
            micBtn.isSelected = micOn
            micBtn.hasContextMenu = true
            buttons.append(micBtn)

            let webcamOn = UserDefaults.standard.bool(forKey: "recordWebcam")
            let webcamSymbol: String = {
                if #available(macOS 14.0, *) {
                    return webcamOn ? "web.camera.fill" : "web.camera"
                }
                return webcamOn ? "camera.fill" : "camera"
            }()
            var webcamBtn = ToolbarButton(
                action: .webcam, sfSymbol: webcamSymbol, tooltip: L("Webcam Overlay"))
            webcamBtn.isSelected = webcamOn
            webcamBtn.hasContextMenu = true
            buttons.append(webcamBtn)

            // Recording settings gear
            buttons.append(
                ToolbarButton(
                    action: .recordSettings, sfSymbol: "gearshape",
                    tooltip: L("Recording Settings")))

            // Allow moving the selection before starting
            buttons.append(
                ToolbarButton(
                    action: .moveSelection, sfSymbol: "arrow.up.and.down.and.arrow.left.and.right",
                    tooltip: L("Move Selection")))

            return buttons
        }

        let enabledActions = ToolbarActionPreferences.enabledRawValuesAfterMigration()

        // 取消 / 移动选区 / 拷贝 / 保存 / 固定在 0.4.3 搬到了横排工具条，
        // 竖排只保留「在新窗口里编辑」这个入口。
        if !isEditorMode {
            buttons.append(
                ToolbarButton(
                    action: .detach, sfSymbol: "arrow.up.forward.app",
                    tooltip: L("Open in Editor Window")))
            buttons.append(ToolbarButton.divider())
        }

        for action in ToolbarCustomAction.rightToolbarActions {
            guard ToolbarActionPreferences.isEnabled(action, in: enabledActions) else { continue }
            // 图像处理那一组（反转 / 调整 / 美化 / 移除背景）单独隔开
            if action == .invertColors, !buttons.isEmpty,
               buttons.last?.isDivider != true {
                buttons.append(ToolbarButton.divider())
            }
            if let button = action.makeToolbarButton(
                translateEnabled: translateEnabled,
                isRecording: isRecording,
                isEditorMode: isEditorMode
            ) {
                buttons.append(button)
            }
        }

        // 四点校正（SnipSpot 1.x 的老功能）：跟取色器那组挨着，单独一栏
        if !isRecording && !isEditorMode {
            buttons.append(ToolbarButton.divider())
            buttons.append(
                ToolbarButton(
                    action: .fourPointCorrect, sfSymbol: "perspective",
                    tooltip: L("Four-Point Correction")))
        }

        // 聚光 / 表情 / 取色器 / 测量：从横排搬过来，单独一组
        if !isRecording {
            buttons.append(ToolbarButton.divider())
            let extraTools: [(AnnotationTool, String, String)] = [
                (.highlight, "sun.max", L("Highlight (Spotlight)")),
                (.stamp, "face.smiling", L("Stamp / Emoji")),
                (.colorSampler, "eyedropper", L("Color Picker")),
                (.measure, "ruler", L("Measure")),
            ]
            let enabledRawValues = UserDefaults.standard.array(forKey: "enabledTools") as? [Int]
            for (tool, symbol, tip) in extraTools {
                if let enabledRawValues, !enabledRawValues.contains(tool.rawValue) { continue }
                buttons.append(ToolbarButton(action: .tool(tool), sfSymbol: symbol, tooltip: tip))
            }
        }

        return buttons
    }
}

extension ToolbarButton {
    /// 分组用的细线占位项。
    static func divider() -> ToolbarButton {
        ToolbarButton(action: .sizeDisplay, sfSymbol: nil, tooltip: "", isDivider: true)
    }
}
