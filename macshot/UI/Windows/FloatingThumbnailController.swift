import Cocoa
import QuickLookUI

enum ImageContextTransform: Int {
    case rotateLeft
    case rotateRight
    case flipHorizontal
    case flipVertical

    var title: String {
        switch self {
        case .rotateLeft: return L("Rotate Left")
        case .rotateRight: return L("Rotate Right")
        case .flipHorizontal: return L("Flip Horizontal")
        case .flipVertical: return L("Flip Vertical")
        }
    }

    var symbolName: String {
        switch self {
        case .rotateLeft: return "rotate.left"
        case .rotateRight: return "rotate.right"
        case .flipHorizontal: return "flip.horizontal"
        case .flipVertical: return "flip.vertical"
        }
    }
}

extension NSImage {
    func macshotTransformed(_ transform: ImageContextTransform) -> NSImage? {
        guard size.width > 0, size.height > 0 else { return nil }

        let sourceSize = size
        let outputSize: NSSize
        switch transform {
        case .rotateLeft, .rotateRight:
            outputSize = NSSize(width: sourceSize.height, height: sourceSize.width)
        case .flipHorizontal, .flipVertical:
            outputSize = sourceSize
        }

        return NSImage(size: outputSize, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.interpolationQuality = .high

            switch transform {
            case .rotateLeft:
                context.translateBy(x: sourceSize.height, y: 0)
                context.rotate(by: .pi / 2)
            case .rotateRight:
                context.translateBy(x: 0, y: sourceSize.width)
                context.rotate(by: -.pi / 2)
            case .flipHorizontal:
                context.translateBy(x: sourceSize.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            case .flipVertical:
                context.translateBy(x: 0, y: sourceSize.height)
                context.scaleBy(x: 1, y: -1)
            }

            self.draw(
                in: NSRect(origin: .zero, size: sourceSize),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            return true
        }
    }
}

enum ImageContextMenu {
    static func item(
        title: String,
        symbolName: String?,
        action: Selector?,
        target: AnyObject?,
        keyEquivalent: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = target
        if let symbolName,
           let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title) {
            item.image = image
        }
        return item
    }

    static func addTransformItems(
        to menu: NSMenu,
        target: AnyObject,
        action: Selector,
        representedObject: Any? = nil
    ) {
        for transform in [ImageContextTransform.rotateLeft, .rotateRight, .flipHorizontal, .flipVertical] {
            let item = item(
                title: transform.title,
                symbolName: transform.symbolName,
                action: action,
                target: target
            )
            item.tag = transform.rawValue
            item.representedObject = representedObject
            menu.addItem(item)
        }
    }

    static func openWithItem(fileURL: URL, target: AnyObject, action: Selector) -> NSMenuItem {
        let root = item(title: L("Open With"), symbolName: "arrow.up.right.square", action: nil, target: nil)
        let submenu = NSMenu()
        let appURLs = orderedApplicationURLs(for: fileURL)
        if appURLs.isEmpty {
            let empty = NSMenuItem(title: L("No Apps Available"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for appURL in appURLs {
                let appItem = NSMenuItem(title: applicationDisplayName(for: appURL), action: action, keyEquivalent: "")
                appItem.target = target
                appItem.representedObject = appURL
                appItem.image = NSWorkspace.shared.icon(forFile: appURL.path)
                appItem.image?.size = NSSize(width: 16, height: 16)
                submenu.addItem(appItem)
            }
        }
        root.submenu = submenu
        return root
    }

    static func shareItem(fileURL: URL, target: AnyObject, action: Selector) -> NSMenuItem {
        let root = item(title: L("Share"), symbolName: "square.and.arrow.up", action: nil, target: nil)
        let submenu = NSMenu()
        let services = NSSharingService.sharingServices(forItems: [fileURL])
        if services.isEmpty {
            let empty = NSMenuItem(title: L("No Share Services"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for service in services {
                let serviceItem = NSMenuItem(title: service.title, action: action, keyEquivalent: "")
                serviceItem.target = target
                serviceItem.representedObject = service
                serviceItem.image = service.image
                serviceItem.image?.size = NSSize(width: 16, height: 16)
                submenu.addItem(serviceItem)
            }
        }
        root.submenu = submenu
        return root
    }

    private static func orderedApplicationURLs(for fileURL: URL) -> [URL] {
        var result: [URL] = []
        if let defaultApp = NSWorkspace.shared.urlForApplication(toOpen: fileURL) {
            result.append(defaultApp)
        }
        for appURL in NSWorkspace.shared.urlsForApplications(toOpen: fileURL) {
            if !result.contains(appURL) {
                result.append(appURL)
            }
        }
        return result
    }

    private static func applicationDisplayName(for appURL: URL) -> String {
        if let bundle = Bundle(url: appURL) {
            if let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
                return name
            }
            if let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !name.isEmpty {
                return name
            }
        }
        return appURL.deletingPathExtension().lastPathComponent
    }
}

/// What a plain click on the floating preview (outside its buttons) does.
enum ThumbnailClickAction: String, CaseIterable {
    case dismiss
    case openEditor
    case copy
    case nothing

    static let userDefaultsKey = "thumbnailClickAction"

    static var current: ThumbnailClickAction {
        UserDefaults.standard.string(forKey: userDefaultsKey).flatMap(Self.init(rawValue:)) ?? .dismiss
    }
}

/// What happens to the floating preview while it is open in the editor.
enum ThumbnailEditBehavior: String, CaseIterable {
    /// Close the preview as soon as the editor opens.
    case dismiss
    /// Keep the preview in the stack; it updates whenever the editor saves.
    case keep
    /// Hide the preview while editing and bring it back on top of the stack
    /// (with the edited image) when the editor closes.
    case returnAfterClose

    static let userDefaultsKey = "thumbnailEditBehavior"

    static var current: ThumbnailEditBehavior {
        UserDefaults.standard.string(forKey: userDefaultsKey).flatMap(Self.init(rawValue:)) ?? .dismiss
    }
}

/// Bookkeeping for a floating preview whose capture is open in one or more
/// editors. Pure (no windows) so it can be tested headless.
struct ThumbnailEditingState: Equatable {
    enum OpenResult: Equatable {
        /// "Close preview": the preview goes away as the editor opens.
        case dismissPreview
        /// The preview stays where it is (dimmed) while editing.
        case keepPreview
        /// The preview leaves the stack until its last editor closes.
        case suspendPreview
    }

    enum CloseResult: Equatable {
        /// No editor opened from this preview was open.
        case ignored
        /// Another editor opened from this preview is still open.
        case stillEditing
        /// The last editor closed; the preview was visible all along.
        case finishedEditing
        /// The last editor closed; the hidden preview goes back on the stack.
        case returnToStack
    }

    /// Editors opened from this preview that are still open. While non-zero
    /// the preview never auto-dismisses.
    private(set) var openEditorCount = 0
    /// Hidden from the stack until its last editor closes.
    private(set) var isSuspended = false

    var isEditing: Bool { openEditorCount > 0 }
    /// The next `editorDidClose()` brings the hidden preview back.
    var returnsOnNextEditorClose: Bool { isSuspended && openEditorCount == 1 }

    mutating func editorWillOpen(_ behavior: ThumbnailEditBehavior) -> OpenResult {
        switch behavior {
        case .dismiss:
            return .dismissPreview
        case .keep:
            openEditorCount += 1
            return .keepPreview
        case .returnAfterClose:
            openEditorCount += 1
            if isSuspended { return .keepPreview }
            isSuspended = true
            return .suspendPreview
        }
    }

    mutating func editorDidClose() -> CloseResult {
        guard openEditorCount > 0 else { return .ignored }
        openEditorCount -= 1
        guard openEditorCount == 0 else { return .stillEditing }
        guard isSuspended else { return .finishedEditing }
        isSuspended = false
        return .returnToStack
    }
}

/// Which floating previews a new preview (or editor output) affects. Pure so
/// the stacking rules can be tested without windows.
struct FloatingThumbnailStackPlan: Equatable {
    /// Index of a preview already showing this history entry; it is updated
    /// in place instead of stacking a duplicate.
    var updateIndex: Int?
    /// Previews to close first ("Replace previous" stacking mode).
    var dismissIndices: [Int]

    init(updateIndex: Int?, dismissIndices: [Int]) {
        self.updateIndex = updateIndex
        self.dismissIndices = dismissIndices
    }

    init(existingEntryIDs: [String?], newEntryID: String?, stacking: Bool) {
        let update = newEntryID.flatMap { id in existingEntryIDs.firstIndex { $0 == id } }
        updateIndex = update
        dismissIndices = stacking ? [] : existingEntryIDs.indices.filter { $0 != update }
    }
}

enum FloatingThumbnailCorner: String {
    case bottomRight
    case bottomLeft
    case topRight
    case topLeft
    /// 贴在刚截取的区域旁边（设置里「截图附近」）。落在哪由 `thumbnailOrigin(near:)` 决定，
    /// 滑入/滑出方向按实际落点推出来。
    case nearCapture

    var isLeft: Bool {
        self == .bottomLeft || self == .topLeft
    }

    var isTop: Bool {
        self == .topLeft || self == .topRight
    }

    /// 给定小窗落点，推出「最接近哪个角」，用来决定滑入/滑出的方向。
    static func direction(for origin: NSPoint, size: NSSize, in frame: NSRect) -> FloatingThumbnailCorner {
        let isLeft = origin.x + size.width / 2 < frame.midX
        // AppKit 的 y 轴朝上：小窗中心在屏幕中线以下 = 底部。
        let isBottom = origin.y + size.height / 2 < frame.midY
        switch (isLeft, isBottom) {
        case (true, true):   return .bottomLeft
        case (true, false):  return .topLeft
        case (false, true):  return .bottomRight
        case (false, false): return .topRight
        }
    }
}

enum ThumbnailDismissGesture {
    case mouseDrag
    case scroll
}

@MainActor
class FloatingThumbnailController: NSObject, NSDraggingSource, QLPreviewPanelDataSource, QLPreviewPanelDelegate {

    private var window: NSPanel?
    private var dismissTask: DispatchWorkItem?
    /// 按住空格临时放大：存着放回小卡片时用的矩形（nil = 没放大）。
    private var magnifyRestoreFrame: NSRect?
    private var magnifyPollTimer: Timer?
    /// 甩出时屏幕边缘的那条提示光带。
    private let edgeHint = SwipeAwayEdgeHint()
    /// 用户点了卡片上的「稍后」：这张预览先不自动消失，也不再是贴图形态。
    /// 再点一次恢复自动消失（比「固定」轻 —— 固定会转成常驻贴图，还得手动收拾）。
    private(set) var isDeferred = false
    private var countdownTimer: Timer?
    private var countdownStartTask: DispatchWorkItem?
    private(set) var image: NSImage
    private var thumbnailView: ThumbnailView?
    private var corner: FloatingThumbnailCorner = .bottomRight
    /// 用户选的位置模式（可能是 `.nearCapture`）。`corner` 只负责滑入/滑出方向。
    private(set) var positionMode: FloatingThumbnailCorner = .nearCapture
    /// History entry ID — used to match and update the thumbnail when the editor saves.
    var historyEntryID: String?
    /// Editable raw image + annotations for opening the thumbnail back in the editor.
    var annotationData: CaptureAnnotationData?
    /// The intended final frame — used instead of window.frame to avoid reading
    /// intermediate positions during slide-in or reflow animations.
    private var targetFrame: NSRect = .zero
    private var dismissDragStartFrame: NSRect?
    private var isInteractiveDismissActive = false
    private var isScrollDismissHostActive = false
    private var quickLookURL: URL?
    var onDismiss: (() -> Void)?
    /// Editors opened from this preview, and whether it waits off the stack.
    private var editing = ThumbnailEditingState()
    var isEditing: Bool { editing.isEditing }
    /// Window opacity when no gesture is fading it: half-transparent while editing.
    private var restingAlpha: CGFloat { isEditing ? 0.5 : 1 }
    /// True while the preview is hidden from the stack until its editor closes.
    var isSuspended: Bool { editing.isSuspended }
    /// False once the preview is on its way out (auto-dismiss animation or a
    /// dismiss gesture): an output must then stack a fresh preview instead of
    /// updating one that is about to disappear.
    var canUpdateInPlace: Bool { window != nil && !isInteractiveDismissActive }
    /// The next editor close brings this hidden preview back on the stack.
    var returnsToStackOnNextEditorClose: Bool { editing.returnsOnNextEditorClose }
    /// Called when the preview leaves the stack to wait for its editor.
    var onSuspended: (() -> Void)?

    // Action callbacks
    var onCopy:     (() -> Void)?
    var onSave:     (() -> Void)?
    /// ⌥ 点「存储」：这一次存到桌面，不改记住的存储目录。
    var onSaveToDesktop: (() -> Void)?
    var onSaveAs:   (() -> Void)?
    var onPin:      (() -> Void)?
    var onEdit:     (() -> Void)?
    #if !OFFLINE
    var onUpload:   (() -> Void)?
    #endif
    var onDelete:   (() -> Void)?
    var onCloseAll: (() -> Void)?
    var onSaveAll:  (() -> Void)?
    var onTransform: ((NSImage) -> Void)?
    var onOCR: (() -> Void)?

    init(image: NSImage) {
        self.image = image
        super.init()
    }

    static func currentThumbnailSize() -> NSSize {
        let scale = CGFloat(UserDefaults.standard.object(forKey: "thumbnailScale") as? Double ?? 1.0)
        return NSSize(width: round(240 * scale), height: round(160 * scale))
    }

    // MARK: - Show

    /// `on` 指定小窗要出现在哪块屏上；多屏时由调用方按选区所在屏传入，
    /// 不传则沿用主屏（老行为）。
    func show(at origin: NSPoint, corner: FloatingThumbnailCorner, on preferredScreen: NSScreen? = nil) {
        positionMode = corner
        guard let screen = preferredScreen ?? NSScreen.preferred else { return }
        let screenFrame = screen.visibleFrame

        // Fit image within max bounds preserving aspect ratio, then enforce
        // a minimum window size so hover buttons always fit (letterbox if needed).
        let padding: CGFloat = 16
        guard image.size.width > 0 && image.size.height > 0 else { return }

        // Fixed thumbnail size scaled by user preference (default 1.0 = 240x160)
        let thumbSize = Self.currentThumbnailSize()

        // Clamp so the thumbnail always fits within the visible screen.
        let clampedX = min(origin.x, screenFrame.maxX - thumbSize.width - padding)
        let finalX = max(screenFrame.minX + padding, clampedX)
        let clampedY = min(origin.y, screenFrame.maxY - thumbSize.height - padding)
        let finalY   = max(screenFrame.minY + padding, clampedY)

        // 「截图附近」不在角上，滑入/滑出方向按实际落点推；四角模式照旧。
        self.corner = corner == .nearCapture
            ? FloatingThumbnailCorner.direction(for: NSPoint(x: finalX, y: finalY),
                                               size: thumbSize, in: screenFrame)
            : corner
        let startX = self.corner.isLeft ? screenFrame.minX - thumbSize.width - 10 : screenFrame.maxX + 10

        let panel = NSPanel(
            contentRect: NSRect(x: startX, y: finalY, width: thumbSize.width, height: thumbSize.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
        panel.acceptsMouseMovedEvents = true

        let view = ThumbnailView(image: image, thumbSize: thumbSize)
        view.frame = NSRect(origin: .zero, size: thumbSize)
        view.autoresizingMask = [.width, .height]
        view.dismissesTowardLeft = self.corner.isLeft

        view.onDragStarted = { [weak self] event in self?.startDrag(event: event) }
        view.onDismissDragStarted = { [weak self] kind in self?.beginDismissDrag(kind: kind) }
        view.onDismissDragChanged = { [weak self] offset in self?.updateDismissDrag(offset: offset) }
        view.onDismissDragEnded = { [weak self] offset in self?.endDismissDrag(offset: offset) }
        view.onDismissDragCancelled = { [weak self] in self?.cancelDismissDrag() }
        view.onContextMenu = { [weak self] event, view in self?.showContextMenu(event: event, in: view) }
        view.onClose    = { [weak self] in self?.dismiss() }
        view.onCopy     = { [weak self] in self?.onCopy?();     self?.dismiss() }
        // ⌥ 点「拷贝」= 拷的是文件，不是图片数据（和右键「拷贝文件」同一条路）。
        view.onCopyFile = { [weak self] in
            guard let self else { return }
            self.copyFileToPasteboard()
            self.dismiss()
        }
        // 存储/另存为要等真的存成功再关卡片：保存面板弹着的时候卡片留在原地，
        // 用户取消也不会莫名其妙少一张。关窗由 AppDelegate 在成功回调里做。
        view.onSave     = { [weak self] in self?.onSave?() }
        view.onSaveToDesktop = { [weak self] in self?.onSaveToDesktop?() }
        view.onPin      = { [weak self] in self?.onPin?();      self?.dismiss() }
        view.onLater    = { [weak self] in self?.toggleDeferred() }
        view.onEdit     = { [weak self] in self?.openEditor() }
        view.onBodyClick = { [weak self] in self?.handleBodyClick() }
        #if !OFFLINE
        view.onUpload   = { [weak self] in self?.onUpload?();   self?.dismiss() }
        #endif
        view.onDelete   = { [weak self] in self?.onDelete?();   self?.dismiss() }
        view.onCloseAll = { [weak self] in self?.onCloseAll?() }
        view.onSaveAll  = { [weak self] in self?.onSaveAll?() }
        view.onHoverEnter = { [weak self] in
            self?.pauseAutoDismiss()
            self?.startMagnifyPoll()
        }
        view.onHoverExit = { [weak self] in
            guard let self else { return }
            // 放大状态下手一挪开不恢复计时，等松手（或点别处）再恢复。
            guard !self.isMagnified else { return }
            self.stopMagnifyPoll()
            self.scheduleAutoDismiss()
        }

        panel.contentView = view
        self.window = panel
        self.thumbnailView = view

        let finalFrame = NSRect(x: finalX, y: finalY, width: thumbSize.width, height: thumbSize.height)
        targetFrame = finalFrame

        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(finalFrame, display: true)
        })

        scheduleAutoDismiss()
    }

    // MARK: - 按住空格临时放大

    var isMagnified: Bool { magnifyRestoreFrame != nil }

    /// 鼠标停在卡片上时按住 ⌃：放大到屏幕中间看细节，松开回到原位。
    /// 只改窗口尺寸、不动任何持久设置，也不抢焦点。
    func setMagnified(_ on: Bool) {
        guard let window else { return }
        if on {
            guard magnifyRestoreFrame == nil else { return }
            guard let screen = window.screen ?? NSScreen.preferred ?? NSScreen.main else { return }
            magnifyRestoreFrame = targetFrame
            pauseAutoDismiss()
            let vf = screen.visibleFrame
            let aspect = targetFrame.height > 0 ? targetFrame.width / targetFrame.height : 1.5
            // 最多放到屏幕可用区域的 72%，同时不超过小卡片的三倍多，免得一下子糊成一片。
            var h = min(vf.height * 0.72, max(targetFrame.height * 2.6, 320))
            var w = h * aspect
            if w > vf.width * 0.76 { w = vf.width * 0.76; h = w / aspect }
            let big = NSRect(x: vf.midX - w / 2, y: vf.midY - h / 2, width: w, height: h)
            applyMagnifiedFrame(big)
            return
        }
        guard let restore = magnifyRestoreFrame else { return }
        magnifyRestoreFrame = nil
        applyMagnifiedFrame(restore)
        guard !isMagnified else { return }
        if thumbnailView?.isHovering == true {
            stopMagnifyPoll()
        } else {
            stopMagnifyPoll()
            scheduleAutoDismiss()
        }
    }

    /// 直接换窗口尺寸（不走动画）：窗口和视图的逻辑尺寸必须同步改，
    /// 动画中间态会出现「按钮放大了、卡片还是原尺寸」的糊图。
    private func applyMagnifiedFrame(_ frame: NSRect) {
        guard let window else { return }
        thumbnailView?.setThumbSize(frame.size)
        thumbnailView?.frame = NSRect(origin: .zero, size: frame.size)
        window.setFrame(frame, display: true)
        window.contentView?.needsDisplay = true
    }

    /// 卡片是 nonactivating 面板，拿不到键盘焦点；本机也没给「一截」辅助功能权限，
    /// 全局 keyDown 监视器收不到空格（0.6.48 实测按空格毫无反应）。
    /// 所以改用「按住 ⌃」——修饰键状态用 NSEvent.modifierFlags 就能读到，
    /// 和 0.6.42「⌥ 改写按钮文案」是同一条路，不需要任何权限。
    private func startMagnifyPoll() {
        guard magnifyPollTimer == nil else { return }
        let timer = Timer(timeInterval: 0.06, repeats: true) { [weak self] _ in
            guard let self else { return }
            let down = NSEvent.modifierFlags.contains(.control)
            if down, !self.isMagnified {
                self.setMagnified(true)
            } else if !down, self.isMagnified {
                self.setMagnified(false)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        magnifyPollTimer = timer
    }

    private func stopMagnifyPoll() {
        magnifyPollTimer?.invalidate()
        magnifyPollTimer = nil
    }

    /// 卡片上的「稍后」：把这张预览留着，但不转成常驻贴图。
    func toggleDeferred() {
        isDeferred.toggle()
        thumbnailView?.isDeferred = isDeferred
        if isDeferred {
            // 取消已排好的消失任务，底部的倒计时条也一起收掉。
            pauseAutoDismiss()
        } else {
            scheduleAutoDismiss()
        }
    }

    private func pauseAutoDismiss() {
        thumbLog("pause")
        dismissTask?.cancel()
        dismissTask = nil
        stopCountdown()
    }

    /// 临时探针：`SNIPSPOT_THUMB_LOG=1` 启动时，把排程/暂停/消失的时间戳写到 /tmp/snipspot_thumb.log，
    /// 用来量「设定 N 秒」和「真正消失」差多少。正常启动不产生任何文件。
    fileprivate func thumbLog(_ message: String) {
        guard ProcessInfo.processInfo.environment["SNIPSPOT_THUMB_LOG"] != nil else { return }
        let line = String(format: "%.3f %@\n", Date().timeIntervalSince1970, message)
        guard let data = line.data(using: .utf8) else { return }
        let url = URL(fileURLWithPath: "/tmp/snipspot_thumb.log")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }

    private func scheduleAutoDismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        guard !isEditing else { return }
        // 点了「稍后」就不自动消失，等用户自己关或再点一次取消。
        guard !isDeferred else { return }
        // 验收时用 `--no-thumbnail-auto-dismiss` 启动，预览就一直留着，
        // 才可能同时看到两个预览（验避让 / 按屏重排用）。
        guard !LaunchFlags.disablesThumbnailAutoDismiss else { return }
        let seconds = UserDefaults.standard.object(forKey: "thumbnailAutoDismiss") as? Int ?? 5
        guard seconds > 0 else { return }
        // 卡片刚出现时鼠标可能就压在它身上（比如「截图附近」正好落在拖拽终点），
        // 这时 AppKit 的 mouseEntered 还没派发，isHovering 仍是 false，
        // 倒计时会照着走 —— 用户刚看清卡片它就自己飞走了。这里直接量一次鼠标位置，
        // 把「已经在卡片上」按悬停处理；等指针移开时 onHoverExit 会重新排程。
        // 注意要用动画终点 targetFrame：卡片是从屏幕外滑进来的，这时 window.frame 还停在起点，
        // 拿它判断永远为 false（0.6.70 第一次就是这么写错、日志里 frame 是 x=1466 的屏外坐标）。
        if targetFrame.contains(NSEvent.mouseLocation) {
            thumbLog("skip: pointer already inside card")
            return
        }
        thumbLog("schedule seconds=\(seconds) hover=\(thumbnailView?.isHovering == true) target=\(targetFrame) win=\(window?.frame ?? .zero) mouse=\(NSEvent.mouseLocation)")
        let task = DispatchWorkItem { [weak self] in
            self?.thumbLog("fire")
            self?.animateOut()
        }
        dismissTask = task
        let deadline = Date().addingTimeInterval(Double(seconds))
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(seconds), execute: task)
        startCountdown(until: deadline)
    }

    // MARK: - 消失倒计时

    /// 消失前最后这段时间，在卡片底边画一条会缩短的细线 —— 让「还剩几秒」看得见，
    /// 而不是等卡片突然飞走。悬停会暂停计时，这条线也跟着消失（悬停时本来不会自动关）。
    private static let countdownWindow: TimeInterval = 1.6

    private func startCountdown(until deadline: Date) {
        stopCountdown()
        // 离消失还早的时候不画，避免一出现就顶着一条线；到点了再真的开画。
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else { return }
        if remaining > Self.countdownWindow {
            let delay = remaining - Self.countdownWindow
            let task = DispatchWorkItem { [weak self] in self?.startCountdown(until: deadline) }
            countdownStartTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
            return
        }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let left = deadline.timeIntervalSinceNow
            if left <= 0 {
                self.thumbnailView?.dismissProgress = nil
                timer.invalidate()
                self.countdownTimer = nil
                return
            }
            self.thumbnailView?.dismissProgress = CGFloat(min(1, left / Self.countdownWindow))
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func stopCountdown() {
        countdownStartTask?.cancel()
        countdownStartTask = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
        thumbnailView?.dismissProgress = nil
    }

    // MARK: - Editing

    /// Open this preview in the editor, applying the "While editing" preference.
    func openEditor() {
        switch editing.editorWillOpen(ThumbnailEditBehavior.current) {
        case .dismissPreview:
            onEdit?()
            dismiss()
            return
        case .keepPreview:
            updateEditingAppearance()
            pauseAutoDismiss()
        case .suspendPreview:
            updateEditingAppearance()
            pauseAutoDismiss()
            window?.orderOut(nil)
            onSuspended?()
        }
        onEdit?()
    }

    /// Called when an editor opened from this preview closes. When the preview
    /// was hidden, `origin` is where it should slide back in.
    func editorDidClose(returnTo origin: NSPoint?) {
        switch editing.editorDidClose() {
        case .ignored, .stillEditing:
            return
        case .finishedEditing:
            updateEditingAppearance()
        case .returnToStack:
            thumbnailView?.isDimmed = false
            slideBackIn(to: origin ?? targetFrame.origin)
        }
        // A preview under the pointer is rescheduled when the pointer leaves
        // it (onHoverExit). Ask where the pointer is rather than the hover
        // flag: a preview hidden while its editor was open never saw the
        // pointer leave.
        if !targetFrame.contains(NSEvent.mouseLocation) { scheduleAutoDismiss() }
    }

    /// An output re-showed this preview's capture: give it a full auto-dismiss
    /// period again (unless it is being edited or hovered).
    func restartAutoDismiss() {
        guard window != nil, !isEditing, !isInteractiveDismissActive,
              thumbnailView?.isHovering != true else { return }
        scheduleAutoDismiss()
    }

    /// Gray out and fade the preview while its editor is open, restore it after.
    private func updateEditingAppearance() {
        thumbnailView?.isDimmed = isEditing
        guard let window, !isInteractiveDismissActive else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            window.animator().alphaValue = restingAlpha
        }
    }

    private func slideBackIn(to origin: NSPoint) {
        guard let window = window, let screen = NSScreen.preferred else { return }
        let finalFrame = NSRect(origin: origin, size: targetFrame.size)
        targetFrame = finalFrame
        let screenFrame = screen.visibleFrame
        let startX = corner.isLeft ? screenFrame.minX - finalFrame.width - 10 : screenFrame.maxX + 10
        window.alphaValue = restingAlpha
        window.setFrame(NSRect(x: startX, y: finalFrame.minY, width: finalFrame.width, height: finalFrame.height), display: false)
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().setFrame(finalFrame, display: true)
        })
    }

    private func handleBodyClick() {
        switch ThumbnailClickAction.current {
        case .dismiss:    dismiss()
        case .openEditor: openEditor()
        case .copy:       onCopy?(); dismiss()
        case .nothing:    break
        }
    }

    func dismiss() {
        edgeHint.hide()
        dismissTask?.cancel()
        dismissTask = nil
        stopMagnifyPoll()
        magnifyRestoreFrame = nil
        stopCountdown()
        isInteractiveDismissActive = false
        isScrollDismissHostActive = false
        dismissDragStartFrame = nil
        window?.orderOut(nil)
        window?.close()
        window = nil
        thumbnailView = nil
        onDismiss?()
        onDismiss = nil
    }

    var windowFrame: NSRect { targetFrame }

    /// The CGWindowID of the thumbnail panel, used for ScreenCaptureKit exclusion.
    var windowNumber: CGWindowID? {
        guard let w = window else { return nil }
        return CGWindowID(w.windowNumber)
    }

    func hideWindow() { window?.orderOut(nil) }
    func showWindow() {
        guard !isSuspended else { return }
        window?.orderFront(nil)
    }

    /// Update the displayed image (e.g. after editor saves new annotations).
    func updateImage(_ newImage: NSImage, annotationData: CaptureAnnotationData? = nil) {
        image = newImage
        self.annotationData = annotationData
        thumbnailView?.updateImage(newImage)
    }

    private func makeCurrentImageFileURL() -> URL? {
        guard let encodedData = ImageEncoder.encode(image) else { return nil }
        let url = TmpScratchDirectory.makeURL(filename: FilenameFormatter.defaultImageFilename())
        do {
            try encodedData.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    private func showContextMenu(event: NSEvent, in view: NSView) {
        let menu = NSMenu()

        let copyItem = ImageContextMenu.item(title: L("Copy"), symbolName: "doc.on.doc", action: #selector(contextCopy), target: self, keyEquivalent: "c")
        copyItem.keyEquivalentModifierMask = [.command]
        menu.addItem(copyItem)

        // ⌘C 拷的是图片本身，粘进访达不会变成文件；「拷贝文件」补这个缺口。
        menu.addItem(ImageContextMenu.item(title: L("Copy File"), symbolName: "doc.on.clipboard", action: #selector(contextCopyFile), target: self))

        menu.addItem(ImageContextMenu.item(title: L("Save"), symbolName: "square.and.arrow.down", action: #selector(contextSave), target: self))
        menu.addItem(ImageContextMenu.item(title: L("Save to Desktop"), symbolName: "desktopcomputer", action: #selector(contextSaveToDesktop), target: self))
        menu.addItem(ImageContextMenu.item(title: L("Save As..."), symbolName: "square.and.arrow.down.on.square", action: #selector(contextSaveAs), target: self))

        // 「存完找不到文件」的唯一解法：直接把人送到存储文件夹。
        if SaveDirectoryAccess.hasConfiguredDirectory {
            menu.addItem(ImageContextMenu.item(title: L("Show Save Folder"), symbolName: "folder", action: #selector(contextRevealSaveFolder), target: self))
        }

        menu.addItem(NSMenuItem.separator())

        menu.addItem(ImageContextMenu.item(title: L("Open in Editor"), symbolName: "pencil", action: #selector(contextOpenEditor), target: self, keyEquivalent: "e"))
        menu.addItem(ImageContextMenu.item(title: L("Pin to Screen"), symbolName: "pin.fill", action: #selector(contextPin), target: self))
        #if !OFFLINE
        menu.addItem(ImageContextMenu.item(title: L("Upload"), symbolName: "icloud.and.arrow.up", action: #selector(contextUpload), target: self))
        #endif
        let quickLookItem = ImageContextMenu.item(title: L("Quick Look"), symbolName: "eye", action: #selector(contextQuickLook), target: self, keyEquivalent: " ")
        quickLookItem.keyEquivalentModifierMask = []
        menu.addItem(quickLookItem)
        menu.addItem(ImageContextMenu.item(title: L("Run OCR & QR"), symbolName: "text.viewfinder", action: #selector(contextOCR), target: self))

        menu.addItem(NSMenuItem.separator())
        ImageContextMenu.addTransformItems(to: menu, target: self, action: #selector(contextTransform(_:)))

        if let fileURL = makeCurrentImageFileURL() {
            menu.addItem(NSMenuItem.separator())
            menu.addItem(ImageContextMenu.openWithItem(fileURL: fileURL, target: self, action: #selector(contextOpenWith(_:))))
            menu.addItem(ImageContextMenu.shareItem(fileURL: fileURL, target: self, action: #selector(contextShare(_:))))
        }

        menu.addItem(NSMenuItem.separator())
        let deleteItem = ImageContextMenu.item(title: L("Delete"), symbolName: "trash", action: #selector(contextDelete), target: self, keyEquivalent: "\u{8}")
        deleteItem.keyEquivalentModifierMask = []
        menu.addItem(deleteItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(ImageContextMenu.item(title: L("Close All"), symbolName: "xmark.circle", action: #selector(contextCloseAll), target: self))
        menu.addItem(ImageContextMenu.item(title: L("Save All to Folder…"), symbolName: "folder", action: #selector(contextSaveAll), target: self))

        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    @objc private func contextCopy() { onCopy?(); dismiss() }

    /// 把这张图写成**给剪贴板用**的文件（放 Caches，保留 7 天），再把这个文件 URL
    /// 放进剪贴板。不能用 `makeCurrentImageFileURL()`：那个目录启动后 5 分钟就被清掉，
    /// 用户过一会儿再粘贴就只剩一个坏链接。
    private func makeClipboardFileURL() -> URL? {
        guard let encodedData = ImageEncoder.encode(image) else { return nil }
        return ClipboardFileBacking.write(encodedData, filename: FilenameFormatter.defaultImageFilename())
    }

    /// 把这张图写成临时文件，再把**文件**（而不是图片数据）放进剪贴板，
    /// 这样在访达、聊天窗口里都能直接粘出一个文件。
    private func copyFileToPasteboard() {
        guard let url = makeClipboardFileURL() else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        if pb.writeObjects([url as NSURL]) {
            InfoHUDController.shared.show(L("File copied"))
        }
    }

    @objc private func contextCopyFile() {
        copyFileToPasteboard()
        dismiss()
    }
    @objc private func contextSave() { onSave?() }
    @objc private func contextSaveAs() { onSaveAs?() }
    @objc private func contextSaveToDesktop() { onSaveToDesktop?() }
    @objc private func contextRevealSaveFolder() {
        guard SaveDirectoryAccess.hasConfiguredDirectory else { return }
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: SaveDirectoryAccess.displayPath)
    }
    @objc private func contextPin() { onPin?(); dismiss() }
    #if !OFFLINE
    @objc private func contextUpload() { onUpload?(); dismiss() }
    #endif
    @objc private func contextOpenEditor() { openEditor() }
    @objc private func contextDelete() { onDelete?(); dismiss() }
    @objc private func contextCloseAll() { onCloseAll?() }
    @objc private func contextSaveAll() { onSaveAll?() }
    @objc private func contextOCR() { onOCR?() }

    @objc private func contextTransform(_ sender: NSMenuItem) {
        guard let transform = ImageContextTransform(rawValue: sender.tag),
              let transformed = image.macshotTransformed(transform) else { return }
        updateImage(transformed)
        onTransform?(transformed)
    }

    @objc private func contextQuickLook() {
        quickLookURL = makeCurrentImageFileURL()
        guard quickLookURL != nil, let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func contextOpenWith(_ sender: NSMenuItem) {
        guard let appURL = sender.representedObject as? URL,
              let fileURL = makeCurrentImageFileURL() else { return }
        NSWorkspace.shared.open(
            [fileURL],
            withApplicationAt: appURL,
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    @objc private func contextShare(_ sender: NSMenuItem) {
        guard let service = sender.representedObject as? NSSharingService,
              let fileURL = makeCurrentImageFileURL() else { return }
        service.perform(withItems: [fileURL])
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { quickLookURL == nil ? 0 : 1 }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        quickLookURL as NSURL?
    }

    /// Animate this thumbnail to a new Y position (used when a lower thumbnail is dismissed).
    func moveTo(origin: NSPoint) {
        guard let window = window else { return }
        guard !isInteractiveDismissActive else { return }
        // 放大着的时候别把它拽回小窗位置，等松手再说。
        guard !isMagnified else { return }
        guard targetFrame.origin != origin else { return }
        let newFrame = NSRect(x: origin.x, y: origin.y, width: targetFrame.width, height: targetFrame.height)
        targetFrame = newFrame
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(newFrame, display: true)
        }
    }

    private func animateOut() {
        thumbLog("animateOut")
        guard let window = window else { return }
        isInteractiveDismissActive = true
        if isScrollDismissHostActive {
            animateScrollDismissHostOut()
            return
        }

        let frame = window.frame
        let offscreenX = offscreenX(for: frame)

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.4
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().setFrame(
                NSRect(x: offscreenX, y: frame.minY, width: frame.width, height: frame.height),
                display: true
            )
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self = self else { return }
            Task { @MainActor [self] in
                self.dismiss()
            }
        })
    }

    private var dismissDirection: CGFloat {
        corner.isLeft ? -1 : 1
    }

    private func visibleScreenFrame(for frame: NSRect) -> NSRect {
        if let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame) || $0.frame.intersects(frame) }) {
            return screen.visibleFrame
        }
        return NSScreen.preferredVisibleFrame
    }

    private func offscreenX(for frame: NSRect) -> CGFloat {
        let screenFrame = visibleScreenFrame(for: frame)
        return corner.isLeft ? screenFrame.minX - frame.width - 10 : screenFrame.maxX + 10
    }

    /// 「松手就甩掉」的位移阈值。以前是 宽*0.05 夹在 8…16（卡片宽 240 → 只有 12pt），
    /// 想轻拖挪个位置也会被甩掉。改成 宽*0.12 夹在 28…34（240 → 28.8pt），
    /// 轻拖挪位和真的甩出去就分开了。
    private func dismissCompletionThreshold(for frame: NSRect) -> CGFloat {
        min(max(frame.width * 0.12, 28), 34)
    }

    /// 光带的进度尺子。和阈值取同一个值，于是「光带满格」正好等于「松手就甩掉」。
    private func dismissProgressDistance(for frame: NSRect) -> CGFloat {
        dismissCompletionThreshold(for: frame)
    }

    private func beginDismissDrag(kind: ThumbnailDismissGesture) {
        guard let window = window else { return }
        dismissTask?.cancel()
        dismissTask = nil
        stopCountdown()
        isInteractiveDismissActive = true

        if dismissDragStartFrame == nil {
            let currentFrame = window.frame
            dismissDragStartFrame = currentFrame
            window.setFrame(currentFrame, display: true, animate: false)
        }

        if kind == .scroll {
            prepareScrollDismissHost()
        }
        updateSwipeHint(progress: 0.12, armed: false)
    }

    /// 甩出提示：跟着拖动进度变亮，越接近「甩得掉」越明显。
    private func updateSwipeHint(progress: CGFloat, armed: Bool) {
        guard let window, let screen = window.screen ?? NSScreen.preferred else {
            edgeHint.hide()
            return
        }
        edgeHint.show(on: screen, towardLeft: dismissDirection < 0,
                      intensity: max(0.12, min(1, progress)), armed: armed)
    }

    private func updateDismissDrag(offset: CGFloat) {
        guard let window = window else { return }
        if dismissDragStartFrame == nil {
            beginDismissDrag(kind: .mouseDrag)
        }
        let startFrame = dismissDragStartFrame ?? window.frame
        let clampedOffset = max(0, offset)
        let progress = min(1, clampedOffset / dismissProgressDistance(for: startFrame))
        updateSwipeHint(progress: progress,
                        armed: clampedOffset >= dismissCompletionThreshold(for: startFrame))

        if isScrollDismissHostActive {
            thumbnailView?.dismissContentOffsetX = clampedOffset * dismissDirection
            window.alphaValue = restingAlpha * (1 - progress * 0.45)
            return
        }

        let frame = NSRect(
            x: startFrame.minX + clampedOffset * dismissDirection,
            y: startFrame.minY,
            width: startFrame.width,
            height: startFrame.height
        )
        window.setFrame(frame, display: true)
        window.alphaValue = restingAlpha * (1 - progress * 0.45)
    }

    private func endDismissDrag(offset: CGFloat) {
        edgeHint.hide()
        let startFrame = dismissDragStartFrame ?? targetFrame
        if offset >= dismissCompletionThreshold(for: startFrame) {
            dismissDragStartFrame = nil
            animateOut()
        } else {
            cancelDismissDrag()
        }
    }

    private func cancelDismissDrag() {
        edgeHint.hide()
        guard let window = window else { return }
        let restoreFrame = dismissDragStartFrame ?? targetFrame
        let wasScrollDismissHostActive = isScrollDismissHostActive
        dismissDragStartFrame = nil
        isInteractiveDismissActive = false
        isScrollDismissHostActive = false

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if wasScrollDismissHostActive {
                thumbnailView?.animator().dismissContentOffsetX = 0
            } else {
                window.animator().setFrame(restoreFrame, display: true)
            }
            window.animator().alphaValue = restingAlpha
        }, completionHandler: { [weak self] in
            guard let self = self else { return }
            Task { @MainActor [self] in
                if wasScrollDismissHostActive, let window = self.window {
                    window.setFrame(self.targetFrame, display: true, animate: false)
                    self.thumbnailView?.resetDismissContentPosition()
                }
            }
        })
    }

    private func prepareScrollDismissHost() {
        guard let window = window, !isScrollDismissHostActive else { return }
        let startFrame = dismissDragStartFrame ?? window.frame
        let offscreenX = offscreenX(for: startFrame)
        let hostX = min(startFrame.minX, offscreenX)
        let hostMaxX = max(startFrame.maxX, offscreenX + startFrame.width)
        let hostFrame = NSRect(
            x: hostX,
            y: startFrame.minY,
            width: hostMaxX - hostX,
            height: startFrame.height
        )

        isScrollDismissHostActive = true
        window.setFrame(hostFrame, display: true, animate: false)
        thumbnailView?.dismissContentBaseX = startFrame.minX - hostFrame.minX
        thumbnailView?.dismissContentOffsetX = 0
    }

    private func animateScrollDismissHostOut() {
        guard let window = window else { return }
        let startFrame = dismissDragStartFrame ?? targetFrame
        let finalOffset = offscreenX(for: startFrame) - startFrame.minX

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            thumbnailView?.animator().dismissContentOffsetX = finalOffset
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self = self else { return }
            Task { @MainActor [self] in
                self.dismiss()
            }
        })
    }

    // MARK: - Drag as file

    private func startDrag(event: NSEvent) {
        guard let view = thumbnailView else { return }
        guard let encodedData = ImageEncoder.encode(image) else { return }

        let tempURL = TmpScratchDirectory.makeURL(filename: FilenameFormatter.defaultImageFilename())
        do { try encodedData.write(to: tempURL) } catch { return }

        let draggingItem = NSDraggingItem(pasteboardWriter: tempURL as NSURL)
        draggingItem.setDraggingFrame(view.bounds, contents: image)
        view.beginDraggingSession(with: [draggingItem], event: event, source: self)
        ExportDragHint.shared.show(text: L("Drop to copy the file"))
        dismissTask?.cancel()
        stopCountdown()
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        ExportDragHint.shared.hide()
        // operation 为空 = 用户中途取消了拖拽（Esc / 松在没接住的地方）。
        // 旧代码不管结果一律 dismiss()，于是「拖出去没成功」也会把预览卡片弄丢。
        guard operation != [] else {
            // 取消拖拽：卡片留着，但要把自动消失的计时接回去 —— startDrag 里把它停了，
            // 不接回来就等于偷偷变成「稍后」，卡片会一直赖在屏幕上。悬停着就先不倒数。
            if thumbnailView?.isHovering == true {
                pauseAutoDismiss()
            } else {
                scheduleAutoDismiss()
            }
            return
        }
        dismiss()
    }
}

// MARK: - Thumbnail View

class ThumbnailView: NSView {

    var onDragStarted: ((NSEvent) -> Void)?
    var onClose:    (() -> Void)?
    var onCopy:     (() -> Void)?
    /// ⌥ 点「拷贝」：拷文件而不是图片数据。
    var onCopyFile: (() -> Void)?
    var onSave:     (() -> Void)?
    var onSaveToDesktop: (() -> Void)?
    var onPin:      (() -> Void)?
    var onEdit:     (() -> Void)?
    /// 「稍后」：这张预览先不自动消失（可再点取消）。
    var onLater:    (() -> Void)?
    /// Click on the image itself (outside the buttons).
    var onBodyClick: (() -> Void)?
    #if !OFFLINE
    var onUpload:   (() -> Void)?
    #endif
    var onDelete:   (() -> Void)?
    var onCloseAll: (() -> Void)?
    var onSaveAll:  (() -> Void)?
    var onHoverEnter: (() -> Void)?
    var onHoverExit:  (() -> Void)?
    var onDismissDragStarted: ((ThumbnailDismissGesture) -> Void)?
    var onDismissDragChanged: ((CGFloat) -> Void)?
    var onDismissDragEnded: ((CGFloat) -> Void)?
    var onDismissDragCancelled: (() -> Void)?
    var onContextMenu: ((NSEvent, NSView) -> Void)?
    var dismissesTowardLeft: Bool = false
    @objc dynamic var dismissContentBaseX: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    @objc dynamic var dismissContentOffsetX: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    /// 已经点过「稍后」：小标常显，提示这张不会自己走。
    var isDeferred: Bool = false {
        didSet { if isDeferred != oldValue { needsDisplay = true } }
    }

    /// Drawn grayed out while the capture is open in an editor.
    var isDimmed: Bool = false {
        didSet { if isDimmed != oldValue { needsDisplay = true } }
    }

    /// 自动消失的剩余比例（1 = 刚开始倒计时，0 = 马上消失）；nil 表示不显示。
    /// 只在消失前的最后一段由 controller 推过来，底部细线用它画长度。
    var dismissProgress: CGFloat? {
        didSet { if dismissProgress != oldValue { needsDisplay = true } }
    }

    private var image: NSImage
    private var thumbSize: NSSize
    private let fitsImageInPreview = UserDefaults.standard.bool(forKey: "thumbnailLetterbox")
    private var dragStartScreenPoint: NSPoint?
    private var pressedButtonRect: NSRect?
    private var dragMode: DragMode = .idle
    private var dismissDragOffset: CGFloat = 0
    private var scrollDismissOffset: CGFloat = 0
    private var isScrollDismissing: Bool = false
    private var scrollGestureStartedOnButton: Bool = false
    private var scrollDismissEndTask: DispatchWorkItem?
    private var scrollDismissGlobalMonitor: Any?
    private var scrollDismissLocalMonitor: Any?
    private(set) var isHovering: Bool = false
    private var modifierMonitor: Any?
    private var localModifierMonitor: Any?
    private var trackingArea: NSTrackingArea?

    // Corner button hit rects (in view coords, updated in draw)
    private var closeBtnRect:  NSRect = .zero
    private var pinBtnRect:    NSRect = .zero
    private(set) var editBtnRect:   NSRect = .zero
    #if !OFFLINE
    private var uploadBtnRect: NSRect = .zero
    #endif
    private(set) var copyBtnRect:   NSRect = .zero
    private(set) var saveBtnRect:   NSRect = .zero
    private(set) var laterBtnRect:  NSRect = .zero

    private var hoveredRect: NSRect = .zero

    private enum DragMode {
        case idle
        case button
        case pending
        case dismissing
        case exporting
    }

    struct ScrollDismissSample {
        let rawDX: CGFloat
        let rawDY: CGFloat
        let didBegin: Bool
        let didEnd: Bool
        let hasGesturePhase: Bool
        let isTrackpadLike: Bool
    }

    deinit {
        removeScrollDismissMonitors()
        stopModifierMonitor()
    }

    func resetDismissContentPosition() {
        dismissContentBaseX = 0
        dismissContentOffsetX = 0
        frame = NSRect(origin: .zero, size: thumbSize)
        needsDisplay = true
    }

    private var controlScale: CGFloat {
        guard thumbSize.width > 0, thumbSize.height > 0 else { return 1 }
        let baseScale = min(bounds.width / 240, bounds.height / 160)
        return min(max(baseScale, 0.55), 2.0)
    }

    private var thumbnailDrawRect: NSRect {
        NSRect(
            x: dismissContentBaseX + dismissContentOffsetX,
            y: 0,
            width: thumbSize.width,
            height: thumbSize.height
        )
    }

    /// 临时放大时把「逻辑尺寸」一起换掉：`thumbnailDrawRect` 用的是 thumbSize，
    /// 只改窗口大小会让按钮按 bounds 放大、卡片却还画成原尺寸，整块糊在一起。
    func setThumbSize(_ size: NSSize) {
        thumbSize = size
        needsDisplay = true
    }

    private func scaled(_ value: CGFloat, minimum: CGFloat = 0) -> CGFloat {
        max(minimum, round(value * controlScale))
    }

    init(image: NSImage, thumbSize: NSSize) {
        self.image = image
        self.thumbSize = thumbSize
        super.init(frame: .zero)
        updateTrackingArea()
    }
    required init?(coder: NSCoder) { fatalError() }

    func updateImage(_ newImage: NSImage) {
        image = newImage
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        updateTrackingArea()
    }

    private func updateTrackingArea() {
        if let old = trackingArea { removeTrackingArea(old) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        needsDisplay = true
        startModifierMonitor()
        onHoverEnter?()
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        hoveredRect = .zero
        needsDisplay = true
        stopModifierMonitor()
        onHoverExit?()
    }

    /// 卡片是 nonactivating 面板，⌥ 按下时 `flagsChanged` 根本不会送进来，
    /// 于是「存储 → 存到桌面」的按钮改写永远不会刷新。这里用事件监视器补上：
    /// 全局监视器管 app 不在前台的情况，本地监视器管前台。
    private func startModifierMonitor() {
        stopModifierMonitor()
        modifierMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] _ in
            DispatchQueue.main.async { self?.needsDisplay = true }
        }
        localModifierMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            self?.needsDisplay = true
            return event
        }
    }

    private func stopModifierMonitor() {
        if let monitor = modifierMonitor { NSEvent.removeMonitor(monitor); modifierMonitor = nil }
        if let monitor = localModifierMonitor { NSEvent.removeMonitor(monitor); localModifierMonitor = nil }
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        var rects = [closeBtnRect, pinBtnRect, editBtnRect, copyBtnRect, saveBtnRect, laterBtnRect]
        #if !OFFLINE
        rects.insert(uploadBtnRect, at: 3)
        #endif
        let hit = rects.first { $0.contains(p) } ?? .zero
        if hit != hoveredRect {
            hoveredRect = hit
            needsDisplay = true
        }
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let r = thumbnailDrawRect
        let cr: CGFloat = 12

        // Rounded clip for entire thumbnail
        let path = NSBezierPath(roundedRect: r, xRadius: cr, yRadius: cr)
        path.addClip()

        // Dark background doubles as the letterbox surface when fitting the image.
        NSColor(white: 0.12, alpha: 1.0).setFill()
        NSBezierPath(roundedRect: r, xRadius: cr, yRadius: cr).fill()

        let scale = fitsImageInPreview
            ? min(r.width / image.size.width, r.height / image.size.height)
            : max(r.width / image.size.width, r.height / image.size.height)
        let drawW = image.size.width * scale
        let drawH = image.size.height * scale
        let drawRect = NSRect(
            x: r.midX - drawW / 2,
            y: r.midY - drawH / 2,
            width: drawW,
            height: drawH
        )
        image.draw(in: drawRect, from: .zero, operation: .copy, fraction: 1.0)

        if isDimmed {
            // A zero-saturation fill in saturation mode keeps only luminosity.
            NSColor.gray.setFill()
            r.fill(using: .saturation)
        }

        // White border
        NSColor.white.withAlphaComponent(0.4).setStroke()
        let border = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: cr, yRadius: cr)
        border.lineWidth = 1.5
        border.stroke()

        // 消失倒计时：卡片底边一条会缩短的细线。深色轨道 + 白色进度，
        // 截图本身偏白或偏黑时都还看得见（纯白细线在白底上=看不见）。
        if let progress = dismissProgress, progress > 0.001 {
            let barH: CGFloat = 3
            let inset: CGFloat = 10
            let fullW = max(0, r.width - inset * 2)
            let trackRect = NSRect(x: r.midX - fullW / 2, y: r.minY + 3, width: fullW, height: barH)
            NSColor.black.withAlphaComponent(0.38).setFill()
            NSBezierPath(roundedRect: trackRect, xRadius: barH / 2, yRadius: barH / 2).fill()

            let barW = fullW * progress
            let barRect = NSRect(x: r.midX - barW / 2, y: trackRect.minY, width: barW, height: barH)
            NSColor.white.withAlphaComponent(0.95).setFill()
            NSBezierPath(roundedRect: barRect, xRadius: barH / 2, yRadius: barH / 2).fill()
        }

        if isDeferred && !isHovering {
            drawLaterPill(in: r)
            drawDeferredBadge(in: r)
        }
        guard isHovering else { return }

        // Semi-transparent dark overlay
        NSColor.black.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: r, xRadius: cr, yRadius: cr).fill()

        let pad = scaled(10, minimum: 5)
        let cornerD = scaled(28, minimum: 18)

        // Corner button definitions: (center, symbol, keyPath to write rect)
        var cornerDefs: [(NSPoint, String)] = [
            (NSPoint(x: r.minX + pad + cornerD/2, y: r.maxY - pad - cornerD/2), "xmark"),
            (NSPoint(x: r.maxX - pad - cornerD/2, y: r.maxY - pad - cornerD/2), "pin.fill"),
            (NSPoint(x: r.minX + pad + cornerD/2, y: r.minY + pad + cornerD/2), "pencil"),
        ]
        #if !OFFLINE
        cornerDefs.append((NSPoint(x: r.maxX - pad - cornerD/2, y: r.minY + pad + cornerD/2), "icloud.and.arrow.up"))
        #endif

        var cornerRects: [NSRect] = []
        for (center, symbol) in cornerDefs {
            let circleRect = NSRect(x: center.x - cornerD/2, y: center.y - cornerD/2, width: cornerD, height: cornerD)
            cornerRects.append(circleRect)
            let isHit = circleRect == hoveredRect

            let circlePath = NSBezierPath(ovalIn: circleRect)
            (isHit ? NSColor.white.withAlphaComponent(0.35) : NSColor.white.withAlphaComponent(0.18)).setFill()
            circlePath.fill()
            NSColor.white.withAlphaComponent(0.5).setStroke()
            circlePath.lineWidth = 1
            circlePath.stroke()

            if let sym = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: scaled(11, minimum: 8), weight: .semibold)
                let colored = sym.withSymbolConfiguration(cfg) ?? sym
                let tinted = tintedWhite(colored)
                let iconSide = scaled(13, minimum: 9)
                let iconSize = NSSize(width: iconSide, height: iconSide)
                let iconRect = NSRect(x: center.x - iconSize.width/2, y: center.y - iconSize.height/2,
                                     width: iconSize.width, height: iconSize.height)
                tinted.draw(in: iconRect, from: NSRect.zero, operation: .sourceOver, fraction: 1.0)
            }
        }
        if cornerRects.count >= 3 {
            closeBtnRect  = cornerRects[0]
            pinBtnRect    = cornerRects[1]
            editBtnRect   = cornerRects[2]
            #if !OFFLINE
            uploadBtnRect = cornerRects[3]
            #endif
        }

        // Center action buttons: Copy + Save
        let centerBtnH = scaled(32, minimum: 18)
        let centerGap = scaled(8, minimum: 4)
        let fontSize = scaled(13, minimum: 9)
        let titleFont = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: titleFont]
        let maxTitleW = max(
            (L("Copy") as NSString).size(withAttributes: titleAttrs).width,
            (L("Copy File") as NSString).size(withAttributes: titleAttrs).width,
            (L("Save") as NSString).size(withAttributes: titleAttrs).width
        )
        let horizontalTextPadding = scaled(32, minimum: 18)
        let preferredCenterW = max(scaled(110, minimum: 64), ceil(maxTitleW + horizontalTextPadding))
        let centerBtnW = min(r.width - pad * 2, preferredCenterW)
        let totalH = centerBtnH * 2 + centerGap
        let btnsY = r.midY - totalH/2

        let copyRect = NSRect(x: r.midX - centerBtnW/2, y: btnsY + centerBtnH + centerGap, width: centerBtnW, height: centerBtnH)
        let saveRect = NSRect(x: r.midX - centerBtnW/2, y: btnsY,                  width: centerBtnW, height: centerBtnH)
        copyBtnRect = copyRect
        saveBtnRect = saveRect

        // 按住 ⌥ 时「拷贝」改写成「拷贝文件」、「存储」改写成「存到桌面」，不用猜这次的效果。
        let optionDown = NSEvent.modifierFlags.contains(.option)
        let copyTitle = optionDown ? L("Copy File") : L("Copy")
        let saveTitle = optionDown ? L("Save to Desktop") : L("Save")
        for (rect, title) in [(copyRect, copyTitle), (saveRect, saveTitle)] {
            let isHit = rect == hoveredRect
            let bg = NSBezierPath(roundedRect: rect, xRadius: centerBtnH/2, yRadius: centerBtnH/2)
            if isHit {
                NSColor.white.withAlphaComponent(0.95).setFill()
            } else {
                NSColor.white.withAlphaComponent(0.85).setFill()
            }
            bg.fill()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: titleFont,
                .foregroundColor: isHit ? NSColor.black : NSColor(white: 0.1, alpha: 1),
            ]
            let str = title as NSString
            let strSize = str.size(withAttributes: attrs)
            str.draw(at: NSPoint(x: rect.midX - strSize.width/2, y: rect.midY - strSize.height/2), withAttributes: attrs)
        }

        drawLaterPill(in: r)
    }

    /// 「稍后」小胶囊：把这张预览先留着，不转贴图。悬停时是按钮；
    /// 点过之后不悬停也常显一行「稍后中」，免得用户以为它还会自己走。
    /// 「稍后中」的常驻角标：右上角一个深底白针的小表。
    /// 只靠底部那行小字不够——用户扫一眼就该分清「这张是我按住的」和「这张只是拖拽失败留下的」。
    /// 悬停时不画，那时候右上角是图钉按钮，别打架。
    private func drawDeferredBadge(in r: NSRect) {
        let d = scaled(21, minimum: 15)
        let inset = scaled(7, minimum: 4)
        let rect = NSRect(x: r.maxX - inset - d, y: r.maxY - inset - d, width: d, height: d)
        // 深底 + 白线：白底截图和白底窗口上都读得出来（白光带在白底隐形那个坑）。
        NSColor.black.withAlphaComponent(0.58).setFill()
        NSBezierPath(roundedRect: rect, xRadius: d / 2, yRadius: d / 2).fill()
        NSColor.white.withAlphaComponent(0.22).setStroke()
        let ring = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: d / 2, yRadius: d / 2)
        ring.lineWidth = 1
        ring.stroke()

        let c = NSPoint(x: rect.midX, y: rect.midY)
        let radius = d * 0.3
        let face = NSBezierPath()
        face.appendArc(withCenter: c, radius: radius, startAngle: 0, endAngle: 360)
        face.lineWidth = max(1, d * 0.07)
        NSColor.white.withAlphaComponent(0.92).setStroke()
        face.stroke()

        let hands = NSBezierPath()
        hands.lineWidth = max(1, d * 0.075)
        hands.lineCapStyle = .round
        hands.move(to: c)
        hands.line(to: NSPoint(x: c.x, y: c.y + radius * 0.7))
        hands.move(to: c)
        hands.line(to: NSPoint(x: c.x + radius * 0.52, y: c.y - radius * 0.34))
        hands.stroke()
    }

    private func drawLaterPill(in r: NSRect) {
        guard isHovering || isDeferred else { laterBtnRect = .zero; return }
        let insetX = scaled(10, minimum: 5) + scaled(28, minimum: 18)
        let laterH = scaled(22, minimum: 16)
        let laterFont = NSFont.systemFont(ofSize: scaled(11, minimum: 8), weight: .medium)
        let title = (isDeferred ? L("Keeping") : L("Later")) as NSString
        let fontAttrs: [NSAttributedString.Key: Any] = [.font: laterFont]
        let textW = title.size(withAttributes: fontAttrs).width
        let wantW = ceil(textW + scaled(24, minimum: 14))
        let pillW = min(wantW, max(laterH, r.width - insetX * 2))
        var x = r.midX - pillW / 2
        x = min(max(x, r.minX + insetX), r.maxX - insetX - pillW)
        // 固定在卡片底边内侧居中：左下是铅笔、右下是上传，中间这块正好空着，
        // 也不会和「拷贝 / 存储」叠在一起。
        let y = r.minY + scaled(8, minimum: 5)
        let rect = NSRect(x: x, y: y, width: pillW, height: laterH)
        laterBtnRect = isHovering ? rect : .zero

        let isHit = rect == hoveredRect
        let pill = NSBezierPath(roundedRect: rect, xRadius: laterH / 2, yRadius: laterH / 2)
        // 悬停时卡片压了一层深色，白胶囊看得见；不悬停时底下就是截图本身，
        // 白底截图上的白胶囊等于隐形（0.6.45 的倒计时白细线踩过同一个坑），所以改深底白字。
        if !isHovering {
            NSColor.black.withAlphaComponent(0.55).setFill()
        } else if isDeferred {
            NSColor.white.withAlphaComponent(isHit ? 0.95 : 0.3).setFill()
        } else {
            NSColor.white.withAlphaComponent(isHit ? 0.95 : 0.2).setFill()
        }
        pill.fill()
        (isHovering ? NSColor.white.withAlphaComponent(0.45) : NSColor.white.withAlphaComponent(0.28)).setStroke()
        pill.lineWidth = 1
        pill.stroke()

        var attrs = fontAttrs
        attrs[.foregroundColor] = (isHovering && isHit) ? NSColor.black : NSColor.white
        let strSize = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: rect.midX - strSize.width / 2, y: rect.midY - strSize.height / 2),
                   withAttributes: attrs)
    }

    private func tintedWhite(_ img: NSImage) -> NSImage {
        let result = NSImage(size: img.size, flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            img.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1.0)
            return true
        }
        return result
    }

    // MARK: - Mouse events

    override func mouseDown(with event: NSEvent) {
        dragStartScreenPoint = screenPoint(for: event)
        dismissDragOffset = 0
        let point = convert(event.locationInWindow, from: nil)
        pressedButtonRect = actionButtonRect(containing: point)
        dragMode = pressedButtonRect == nil ? .pending : .button
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartScreenPoint else { return }
        let current = screenPoint(for: event)

        switch dragMode {
        case .exporting:
            return
        case .dismissing:
            dismissDragOffset = max(0, (current.x - start.x) * dismissDirection)
            onDismissDragChanged?(dismissDragOffset)
            return
        case .idle, .pending, .button:
            break
        }

        let dx = current.x - start.x
        let dy = current.y - start.y
        let distance = hypot(dx, dy)
        guard distance > (dragMode == .button ? 8 : 4) else { return }

        let directionalOffset = dx * dismissDirection
        let isEdgewardDismiss = directionalOffset > 6 && abs(dx) >= max(6, abs(dy) * 0.35)
        if isEdgewardDismiss {
            dragMode = .dismissing
            dismissDragOffset = directionalOffset
            onDismissDragStarted?(.mouseDrag)
            onDismissDragChanged?(dismissDragOffset)
        } else if distance > 8 {
            dragMode = .exporting
            dragStartScreenPoint = nil
            onDragStarted?(event)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if dragMode == .dismissing {
            onDismissDragEnded?(dismissDragOffset)
            resetMouseDragState()
            return
        }

        guard dragStartScreenPoint != nil else {
            resetMouseDragState()
            return
        }
        dragStartScreenPoint = nil
        let p = convert(event.locationInWindow, from: nil)
        defer { resetMouseDragState() }
        // Releasing off a pressed button cancels the click, including body actions.
        if let pressedButtonRect, actionButtonRect(containing: p) != pressedButtonRect { return }

        if closeBtnRect.contains(p)  { onClose?();  return }
        if pinBtnRect.contains(p)    { onPin?();    return }
        if editBtnRect.contains(p)   { onEdit?();   return }
        #if !OFFLINE
        if uploadBtnRect.contains(p) { onUpload?(); return }
        #endif
        if copyBtnRect.contains(p) {
            // ⌥ 点「拷贝」= 这次拷文件（能粘成文件，不再只是图片数据）。
            let optionDown = event.modifierFlags.contains(.option)
                || NSEvent.modifierFlags.contains(.option)
            if optionDown { onCopyFile?() } else { onCopy?() }
            return
        }
        if laterBtnRect.contains(p)  { onLater?();  return }
        if saveBtnRect.contains(p) {
            // ⌥ 点「存储」= 这次存到桌面，不动记住的存储目录。
            // 合成事件的 modifierFlags 不一定带上 ⌥，所以同时看全局状态。
            let optionDown = event.modifierFlags.contains(.option)
                || NSEvent.modifierFlags.contains(.option)
            if optionDown { onSaveToDesktop?() } else { onSave?() }
            return
        }

        // Click anywhere else on the thumbnail: the action chosen in Settings
        if isHovering { onBodyClick?() }
    }

    /// ⌥ 按下/松开时重画，按钮上的「存储 / 存到桌面」跟着变。
    override func flagsChanged(with event: NSEvent) {
        if isHovering { needsDisplay = true }
        super.flagsChanged(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        handleScrollDismiss(sample: Self.scrollDismissSample(from: event), isOverButton: false)
    }

    func handleScrollDismiss(sample: ScrollDismissSample, isOverButton: Bool?) {
        guard sample.isTrackpadLike else { return }

        if sample.didBegin {
            scrollDismissOffset = 0
            isScrollDismissing = false
            scrollGestureStartedOnButton = isOverButton ?? false
            scrollDismissEndTask?.cancel()
            scrollDismissEndTask = nil
        } else if !isScrollDismissing && scrollDismissOffset == 0 && scrollDismissEndTask == nil {
            scrollGestureStartedOnButton = isOverButton ?? scrollGestureStartedOnButton
        }

        guard !scrollGestureStartedOnButton else {
            if sample.didEnd {
                scrollGestureStartedOnButton = false
            }
            return
        }
        guard isScrollDismissing || abs(sample.rawDX) > max(0.5, abs(sample.rawDY) * 0.35) else { return }

        let directionalDelta = sample.rawDX * dismissDirection
        if directionalDelta > 0 {
            if !isScrollDismissing {
                isScrollDismissing = true
                installScrollDismissMonitors()
                onDismissDragStarted?(.scroll)
            }
            scrollDismissOffset += directionalDelta
            onDismissDragChanged?(scrollDismissOffset)
            scheduleScrollDismissEnd(after: scrollDismissFallbackDelay(for: sample))
        } else if isScrollDismissing {
            scrollDismissOffset = max(0, scrollDismissOffset + directionalDelta)
            onDismissDragChanged?(scrollDismissOffset)
            scheduleScrollDismissEnd(after: scrollDismissFallbackDelay(for: sample))
        }

        if sample.didEnd {
            scrollGestureStartedOnButton = false
            scheduleScrollDismissEnd(after: 0.04)
        }
    }

    override func swipe(with event: NSEvent) {
        let directionalDelta = event.deltaX * dismissDirection
        guard directionalDelta > 0 else { return }
        scrollDismissEndTask?.cancel()
        scrollDismissEndTask = nil
        scrollDismissOffset = 0
        isScrollDismissing = true
        scrollGestureStartedOnButton = false
        removeScrollDismissMonitors()
        onDismissDragStarted?(.scroll)
        onDismissDragChanged?(120)
        onDismissDragEnded?(120)
        isScrollDismissing = false
    }

    private var dismissDirection: CGFloat {
        dismissesTowardLeft ? -1 : 1
    }

    private func resetMouseDragState() {
        dragStartScreenPoint = nil
        pressedButtonRect = nil
        dragMode = .idle
        dismissDragOffset = 0
    }

    private func screenPoint(for event: NSEvent) -> NSPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }

    private func actionButtonRect(containing point: NSPoint) -> NSRect? {
        var rects = [closeBtnRect, pinBtnRect, editBtnRect, copyBtnRect, saveBtnRect, laterBtnRect]
        #if !OFFLINE
        rects.insert(uploadBtnRect, at: 3)
        #endif
        return rects.first { !$0.isEmpty && $0.contains(point) }
    }

    private static func scrollDismissSample(from event: NSEvent) -> ScrollDismissSample {
        let didEnd = event.phase.contains(.ended)
            || event.phase.contains(.cancelled)
            || event.momentumPhase.contains(.ended)
            || event.momentumPhase.contains(.cancelled)
        let hasGesturePhase = event.phase != [] || event.momentumPhase != []
        return ScrollDismissSample(
            rawDX: event.scrollingDeltaX,
            rawDY: event.scrollingDeltaY,
            didBegin: event.phase.contains(.began),
            didEnd: didEnd,
            hasGesturePhase: hasGesturePhase,
            isTrackpadLike: hasGesturePhase || event.hasPreciseScrollingDeltas
        )
    }

    private func installScrollDismissMonitors() {
        guard scrollDismissGlobalMonitor == nil && scrollDismissLocalMonitor == nil else { return }

        scrollDismissGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let sample = Self.scrollDismissSample(from: event)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.isScrollDismissing else { return }
                self.handleScrollDismiss(sample: sample, isOverButton: nil)
            }
        }

        scrollDismissLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self = self, self.isScrollDismissing else { return event }
            if let eventWindow = event.window, eventWindow === self.window { return event }
            self.handleScrollDismiss(sample: Self.scrollDismissSample(from: event), isOverButton: nil)
            return event
        }
    }

    private func removeScrollDismissMonitors() {
        if let monitor = scrollDismissGlobalMonitor {
            NSEvent.removeMonitor(monitor)
            scrollDismissGlobalMonitor = nil
        }
        if let monitor = scrollDismissLocalMonitor {
            NSEvent.removeMonitor(monitor)
            scrollDismissLocalMonitor = nil
        }
    }

    private func scheduleScrollDismissEnd(after delay: TimeInterval = 0.12) {
        scrollDismissEndTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            self?.finishScrollDismiss()
        }
        scrollDismissEndTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }

    private func scrollDismissFallbackDelay(for sample: ScrollDismissSample) -> TimeInterval {
        sample.hasGesturePhase ? 0.8 : 0.45
    }

    func finishScrollDismiss() {
        scrollDismissEndTask?.cancel()
        scrollDismissEndTask = nil
        removeScrollDismissMonitors()
        guard scrollDismissOffset > 0 else {
            let wasDismissing = isScrollDismissing
            isScrollDismissing = false
            scrollGestureStartedOnButton = false
            if wasDismissing { onDismissDragCancelled?() }
            return
        }
        let offset = scrollDismissOffset
        scrollDismissOffset = 0
        isScrollDismissing = false
        scrollGestureStartedOnButton = false
        onDismissDragEnded?(offset)
    }

    override func rightMouseDown(with event: NSEvent) {
        onContextMenu?(event, self)
    }
}
