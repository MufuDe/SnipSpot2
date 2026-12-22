import Cocoa
import UniformTypeIdentifiers

/// Where a pin opens when it comes straight from a capture selection. Pins
/// from history, the clipboard, thumbnails and the editor have no on-screen
/// origin and always open centered.
enum PinPlacement: Int, CaseIterable {
    case screenCenter = 0
    case captureLocation = 1

    static let userDefaultsKey = "pinPlacement"

    static var current: PinPlacement {
        get {
            // 默认贴回原来的位置（SnipSpot 的手感）；想要居中到设置里改。
            // 注意不能只靠 integer(forKey:) 判默认值——键不存在时它返回 0，
            // 正好等于 screenCenter，默认值就永远轮不到。
            guard UserDefaults.standard.object(forKey: userDefaultsKey) != nil else { return .captureLocation }
            return PinPlacement(rawValue: UserDefaults.standard.integer(forKey: userDefaultsKey)) ?? .captureLocation
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: userDefaultsKey)
        }
    }

    var title: String {
        switch self {
        case .screenCenter:
            return L("Center of screen")
        case .captureLocation:
            return L("Original capture position")
        }
    }
}

/// Where a pin's pixels came from on screen.
struct PinSource: Equatable {
    /// The captured region, in global AppKit screen coordinates.
    var rect: NSRect
    /// Where that region sits inside the pinned image when it is larger than
    /// the region (beautify). Nil centers the image on the region.
    var contentOrigin: NSPoint? = nil
}

@MainActor
protocol PinWindowControllerDelegate: AnyObject {
    func pinWindowDidClose(_ controller: PinWindowController)
}

@MainActor
class PinWindowController {

    weak var delegate: PinWindowControllerDelegate?

    private var window: NSPanel?
    private var pinView: PinView?
    private var image: NSImage
    private let initialWindowSize: NSSize
    private static let minScale: CGFloat = 0.1
    private static let maxScale: CGFloat = 5.0
    /// A new pin never covers more than this much of its screen.
    private nonisolated static let maxScreenFraction: CGFloat = 0.8

    /// `source` is only honored when the user chose `PinPlacement.captureLocation`.
    init(image: NSImage, source: PinSource? = nil) {
        self.image = image

        let size = image.size
        // An initializer can't bail, and a pin is worth showing even if macOS
        // reports no display right now (it will land on one when a display
        // returns), so fall back to a plausible frame.
        let frame = Self.initialFrame(
            imageSize: size,
            source: source,
            placement: PinPlacement.current,
            screenFrames: NSScreen.screens.map(\.frame),
            preferredVisibleFrame: NSScreen.preferredVisibleFrame
        )
        let windowSize = frame.size
        self.initialWindowSize = windowSize

        let panel = PinPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = Self.shadowDefault
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentAspectRatio = size
        // Allow scroll/magnify events to reach the view even when panel is not key
        panel.becomesKeyOnlyIfNeeded = true

        let view = PinView(image: image)
        view.frame = NSRect(origin: .zero, size: windowSize)
        view.autoresizingMask = [.width, .height]
        view.onClose = { [weak self] in
            self?.close()
        }
        view.onToggleShadow = { [weak self] in
            self?.toggleShadow()
        }
        view.onEdit = { [weak self] in
            self?.openInEditor()
        }
        view.onZoom = { [weak self] factor, viewPoint in
            self?.zoom(by: factor, around: viewPoint)
        }
        view.onResetZoom = { [weak self] in
            self?.resetZoom()
        }

        view.shadowShown = Self.shadowDefault
        panel.contentView = view
        self.window = panel
        self.pinView = view
    }

    /// The pin's first window frame: centered on the preferred screen, or with
    /// `.captureLocation`, the captured content back over its region on the
    /// screen it came from.
    nonisolated static func initialFrame(
        imageSize size: NSSize,
        source: PinSource?,
        placement: PinPlacement,
        screenFrames: [NSRect],
        preferredVisibleFrame: NSRect
    ) -> NSRect {
        if placement == .captureLocation, let source, size.width > 0, size.height > 0,
           let frame = captureLocationFrame(imageSize: size, source: source, screenFrames: screenFrames) {
            return frame
        }

        // Center on screen, cap at 80% of screen size
        let screenFrame = preferredVisibleFrame
        let maxW = screenFrame.width * maxScreenFraction
        let maxH = screenFrame.height * maxScreenFraction
        let scale = min(1.0, min(maxW / size.width, maxH / size.height))
        let windowSize = NSSize(width: size.width * scale, height: size.height * scale)
        let origin = NSPoint(
            x: screenFrame.midX - windowSize.width / 2,
            y: screenFrame.midY - windowSize.height / 2
        )
        return NSRect(origin: origin, size: windowSize)
    }

    private nonisolated static func captureLocationFrame(imageSize size: NSSize, source: PinSource, screenFrames: [NSRect]) -> NSRect? {
        let rect = source.rect
        func area(_ screen: NSRect) -> CGFloat {
            let overlap = rect.intersection(screen)
            return overlap.width * overlap.height
        }
        // Like cross-screen stitching, a sliver under a point (pixel snapping
        // rounding past an edge) doesn't make a selection span that display.
        let overlapping = screenFrames.filter {
            let overlap = rect.intersection($0)
            return overlap.width >= 1 && overlap.height >= 1
        }
        // No overlap means the display it was captured from is gone.
        guard let screen = overlapping.max(by: { area($0) < area($1) }) else { return nil }

        // Align the content's center, not the image's, with the region's.
        let contentCenter = source.contentOrigin.map {
            NSPoint(x: $0.x + rect.width / 2, y: $0.y + rect.height / 2)
        } ?? NSPoint(x: size.width / 2, y: size.height / 2)

        func placed(scale: CGFloat) -> NSRect {
            NSRect(
                x: rect.midX - contentCenter.x * scale,
                y: rect.midY - contentCenter.y * scale,
                width: size.width * scale,
                height: size.height * scale
            )
        }

        // A selection spanning displays already lies exactly where it was
        // captured; fitting it onto one screen would move it.
        if overlapping.count > 1 {
            return placed(scale: 1)
        }

        // Same 80% cap as a centered pin; a larger capture shrinks around its
        // center. The clamp also absorbs pixel snapping past the screen edge.
        let maxW = screen.width * maxScreenFraction
        let maxH = screen.height * maxScreenFraction
        let scale = min(1.0, min(maxW / size.width, maxH / size.height))
        var frame = placed(scale: scale)
        frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, screen.minY), screen.maxY - frame.height)
        return frame
    }

    private func zoom(by factor: CGFloat, around viewPoint: NSPoint) {
        guard let window = window else { return }
        let oldFrame = window.frame
        let oldSize = oldFrame.size

        // Compute new size, clamped
        let currentScale = oldSize.width / initialWindowSize.width
        let newScale = min(Self.maxScale, max(Self.minScale, currentScale * factor))
        if abs(newScale - currentScale) < 0.001 { return }

        let newSize = NSSize(
            width: round(initialWindowSize.width * newScale),
            height: round(initialWindowSize.height * newScale)
        )

        // Anchor: the screen point under the cursor stays fixed
        let cursorScreenPoint = NSPoint(
            x: oldFrame.origin.x + viewPoint.x,
            y: oldFrame.origin.y + viewPoint.y
        )
        let fractionX = viewPoint.x / oldSize.width
        let fractionY = viewPoint.y / oldSize.height
        let newOrigin = NSPoint(
            x: cursorScreenPoint.x - fractionX * newSize.width,
            y: cursorScreenPoint.y - fractionY * newSize.height
        )

        window.setFrame(NSRect(origin: newOrigin, size: newSize), display: true)
        pinView?.zoomPercent = Int(round(newScale * 100))
    }

    private func resetZoom() {
        guard let window = window else { return }
        let oldFrame = window.frame
        let centerX = oldFrame.midX
        let centerY = oldFrame.midY
        let newOrigin = NSPoint(
            x: centerX - initialWindowSize.width / 2,
            y: centerY - initialWindowSize.height / 2
        )
        window.setFrame(NSRect(origin: newOrigin, size: initialWindowSize), display: true)
        pinView?.zoomPercent = 100
    }

    func show() {
        // 被「显示/隐藏贴图」统一藏起来时，新建贴图也保持隐藏，
        // 否则藏一批、又冒出来新的一张，状态就乱了。
        if Self.pinsHidden {
            hiddenByToggle = true
            return
        }
        window?.orderFrontRegardless()
    }

    // MARK: - 全局显隐（⇧F3 / 状态菜单）
    /// 所有贴图是否被统一隐藏。新贴图沿用这个状态。
    static var pinsHidden = false
    private var hiddenByToggle = false

    /// 由 AppDelegate 统一调用；`hidden = true` 只是藏起来，不销毁贴图。
    func setHiddenByToggle(_ hidden: Bool) {
        hiddenByToggle = hidden
        if hidden { window?.orderOut(nil) } else { window?.orderFrontRegardless() }
    }

    /// 贴图自己关掉（关闭按钮 / Esc）后要让全局状态知道少了一张。
    var isHiddenByToggle: Bool { hiddenByToggle }

    func close() {
        window?.orderOut(nil)
        window?.close()
        window = nil
        pinView = nil
        delegate?.pinWindowDidClose(self)
    }

    /// 编辑贴图：不走独立编辑窗口，回到首次截图那套 overlay 取景框，
    /// 工具条直接浮在贴图原位、选区外不遮罩。改完写回这张贴图本身。
    private func openInEditor() {
        guard let app = NSApp.delegate as? AppDelegate else {
            DetachedEditorWindowController.open(image: image)
            return
        }
        app.beginEditingPin(self)
    }

    /// 编辑期间要用到的原始图像与它在屏幕上的位置。
    var imageForEditing: NSImage { image }
    var frameForEditing: NSRect { window?.frame ?? .zero }

    /// 编辑确认后把新图写回贴图：窗口尺寸不变，只换内容。
    func replaceImage(_ newImage: NSImage) {
        image = newImage
        pinView?.setImage(newImage)
    }

    // MARK: - 阴影

    /// 全局默认（状态菜单里那个开关）。新建贴图沿用它。
    static var shadowDefault: Bool {
        get { UserDefaults.standard.object(forKey: "pinShadowEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "pinShadowEnabled") }
    }

    /// 这张贴图自己被单独设置过阴影，就不再跟随全局。
    private var shadowOverride: Bool?

    var showsShadow: Bool { window?.hasShadow ?? Self.shadowDefault }

    /// 用户在这张贴图上手动切换阴影：记为单张覆盖。
    func toggleShadow() {
        setShadow(!showsShadow, isOverride: true)
    }

    func setShadow(_ on: Bool, isOverride: Bool) {
        if isOverride { shadowOverride = on }
        window?.hasShadow = on
        pinView?.shadowShown = on
    }

    /// 全局开关变化时调用：只有没被单独设置过的贴图才跟随。
    func applyGlobalShadow(_ on: Bool) {
        guard shadowOverride == nil else { return }
        window?.hasShadow = on
        pinView?.shadowShown = on
    }
}

// MARK: - Pin Panel (receives gesture events without activating the app)

private class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    // Don't let Cmd+Q propagate to the app — just close the pin
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if KeyboardShortcutMatcher.matches(event, character: "q", modifiers: .command) {
            (contentView as? PinView)?.onClose?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

// MARK: - Pin Content View

private class PinView: NSView {

    var onClose: (() -> Void)?
    var onEdit: (() -> Void)?
    var onToggleShadow: (() -> Void)?
    /// 当前这张贴图有没有阴影（右键菜单里打勾用）
    var shadowShown = true
    var onZoom: ((CGFloat, NSPoint) -> Void)?
    var onResetZoom: (() -> Void)?

    private var image: NSImage
    private var closeButton: NSButton?
    private var editButton: NSButton?
    private var zoomLabel: NSTextField?
    private var trackingArea: NSTrackingArea?
    private var isHovering = false

    var zoomPercent: Int = 100 {
        didSet {
            zoomLabel?.stringValue = "\(zoomPercent)%"
            zoomLabel?.sizeToFit()
            needsLayout = true
        }
    }

    init(image: NSImage) {
        self.image = image
        super.init(frame: .zero)
        setupButtons()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(_ newImage: NSImage) {
        image = newImage
        needsDisplay = true
    }

    private func makeOverlayButton(symbol: String, action: Selector) -> NSButton {
        let btn = NSButton(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        btn.bezelStyle = .circular
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 12
        btn.layer?.backgroundColor = NSColor(white: 0, alpha: 0.6).cgColor
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        btn.image = img
        btn.contentTintColor = .white
        btn.target = self
        btn.action = action
        btn.isHidden = true
        return btn
    }

    private func setupButtons() {
        let edit = makeOverlayButton(symbol: "pencil", action: #selector(editClicked))
        addSubview(edit)
        editButton = edit

        let close = makeOverlayButton(symbol: "xmark", action: #selector(closeClicked))
        addSubview(close)
        closeButton = close

        let label = VerticallyCenteredTextField(labelWithString: "100%")
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        label.textColor = .white
        label.isBezeled = false
        label.drawsBackground = false
        label.isEditable = false
        label.isSelectable = false
        label.wantsLayer = true
        label.layer?.cornerRadius = 12
        label.layer?.backgroundColor = NSColor(white: 0, alpha: 0.6).cgColor
        label.alignment = .center
        label.isHidden = true
        addSubview(label)
        zoomLabel = label
    }

    @objc private func closeClicked() {
        onClose?()
    }

    @objc private func editClicked() {
        onEdit?()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        editButton?.isHidden = false
        closeButton?.isHidden = false
        zoomLabel?.isHidden = false
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        editButton?.isHidden = true
        closeButton?.isHidden = true
        zoomLabel?.isHidden = true
    }

    override func layout() {
        super.layout()
        // Close button top-right, edit button to its left, zoom label to its left
        let btnSize: CGFloat = 24
        let btnY = bounds.maxY - 30
        let btnCenterY = btnY + btnSize / 2
        closeButton?.frame = NSRect(x: bounds.maxX - 30, y: btnY, width: btnSize, height: btnSize)
        editButton?.frame  = NSRect(x: bounds.maxX - 58, y: btnY, width: btnSize, height: btnSize)
        if let label = zoomLabel {
            let labelW = max(label.intrinsicContentSize.width + 14, 42)
            label.frame = NSRect(
                x: bounds.maxX - 58 - labelW - 6,
                y: btnY,
                width: labelW,
                height: btnSize
            )
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        // 贴图就是原来那块矩形，不做圆角
        let path = NSBezierPath(rect: bounds)
        path.addClip()
        image.draw(in: bounds, from: .zero, operation: .copy, fraction: 1.0)

        // Subtle border
        NSColor.white.withAlphaComponent(0.3).setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()
    }

    // Right-click context menu
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: L("Copy"), action: #selector(copyImage), keyEquivalent: "c")
        menu.addItem(withTitle: L("Save As..."), action: #selector(saveImage), keyEquivalent: "s")
        menu.addItem(NSMenuItem.separator())
        let shadowItem = menu.addItem(
            withTitle: L("Show Shadow"), action: #selector(toggleShadowClicked), keyEquivalent: "")
        shadowItem.state = shadowShown ? .on : .off
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: L("Close"), action: #selector(closeClicked), keyEquivalent: "")
        for item in menu.items {
            item.target = self
        }
        return menu
    }

    @objc private func toggleShadowClicked() {
        onToggleShadow?()
    }

    @objc private func copyImage() {
        ImageEncoder.copyToClipboard(image)
    }

    @objc private func saveImage() {
        ImageSaveService.showSavePanel(for: image, panelLevel: .floating)
    }

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if let label = zoomLabel, !label.isHidden, label.frame.contains(loc) {
            onResetZoom?()
            return
        }
        super.mouseDown(with: event)
    }

    // Scroll to zoom (mouse wheel and trackpad two-finger scroll)
    override func scrollWheel(with event: NSEvent) {
        let delta = event.scrollingDeltaY
        guard abs(delta) > 0.01 else { return }
        // Trackpad sends fine-grained deltas; mouse wheel sends larger discrete steps
        let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.005 : 0.03
        let factor: CGFloat = 1.0 + delta * sensitivity
        let loc = convert(event.locationInWindow, from: nil)
        onZoom?(factor, loc)
    }

    // Pinch to zoom
    override func magnify(with event: NSEvent) {
        let factor = 1.0 + event.magnification
        let loc = convert(event.locationInWindow, from: nil)
        onZoom?(factor, loc)
    }

    // Keyboard: Escape to close
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onClose?()
        } else {
            super.keyDown(with: event)
        }
    }
}

// MARK: - Vertically centered NSTextField

private class VerticallyCenteredCell: NSTextFieldCell {
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        let textSize = cellSize(forBounds: rect)
        let y = max(0, (rect.height - textSize.height) / 2)
        return NSRect(x: rect.origin.x, y: rect.origin.y + y, width: rect.width, height: textSize.height)
    }
}

private class VerticallyCenteredTextField: NSTextField {
    override class var cellClass: AnyClass? {
        get { VerticallyCenteredCell.self }
        set {}
    }
}
