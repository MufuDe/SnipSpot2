import Cocoa

/// Real NSView for a single toolbar button. Handles its own hover, press, drawing.
/// Matches the existing dark toolbar look: purple accent, SF Symbols, color swatches.
class ToolbarButtonView: NSView {

    var action: ToolbarButtonAction
    var sfSymbol: String?
    var isOn: Bool = false { didSet { if oldValue != isOn { cachedIcon = nil; needsDisplay = true } } }
    var tintColor: NSColor = ToolbarLayout.iconColor { didSet { cachedIcon = nil; cachedIconIsOn = nil; needsDisplay = true } }
    var selectedTintColor: NSColor? { didSet { cachedIcon = nil; cachedIconIsOn = nil; needsDisplay = true } }
    var swatchColor: NSColor? { didSet { needsDisplay = true } }
    /// 色块右下角的数字角标（1–9 选色提示）
    var badgeText: String? { didSet { needsDisplay = true } }
    var hasContextMenu: Bool = false
    /// 禁用态：图标降透明、不响应悬停和点击
    var isDisabled: Bool = false { didSet { if oldValue != isDisabled { cachedIcon = nil; isHovered = false; needsDisplay = true } } }
    /// Mic input level (0–1). When > 0, draws a green fill from the bottom of the button.
    var micLevel: Float = 0 { didSet { if abs(oldValue - micLevel) > 0.005 { needsDisplay = true } } }

    private var isHovered: Bool = false
    /// 键盘触发的短暂高亮：让人看到「我按的这个键，对应的是这个按钮」。
    private var isFlashing: Bool = false
    private var flashToken: Int = 0
    var isPressed: Bool = false
    private var trackingArea: NSTrackingArea?
    private var suppressHoverStartPoint: NSPoint?
    private var cachedIcon: NSImage?       // cached tinted SF Symbol for current state
    private var cachedIconIsOn: Bool?       // the isOn state when icon was cached

    /// Shared cross-instance cache: avoids re-rasterizing SF Symbols when toolbar is rebuilt.
    /// Key: "symbolName|isOn|colorHex"
    private static var iconCache: [String: NSImage] = [:]

    private static func cacheKey(name: String, isOn: Bool, color: NSColor) -> String {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        rgb.getRed(&r, green: &g, blue: &b, alpha: &a)
        // alpha 也要进 key，否则禁用态的降透明图标会命中不透明的缓存
        return "\(name)|\(isOn)|\(Int(r*255)),\(Int(g*255)),\(Int(b*255)),\(Int(a*100))"
    }

    var onClick: ((ToolbarButtonAction) -> Void)?
    /// 禁用态被点击时也回一句原因——按钮灰着点上去毫无反应，用户会以为坏了。
    var onDisabledClick: (() -> Void)?
    var onMouseDown: ((ToolbarButtonAction) -> Void)?
    var onRightClick: ((ToolbarButtonAction, NSView) -> Void)?
    var onHover: ((ToolbarButtonAction, Bool) -> Void)?  // (action, isHovered)

    static let size: CGFloat = 32
    private static let radius: CGFloat = 6

    var tooltipText: String = ""

    init(action: ToolbarButtonAction, sfSymbol: String?, tooltip: String) {
        self.action = action
        self.sfSymbol = sfSymbol
        self.tooltipText = tooltip
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(with data: ToolbarButton) {
        action = data.action
        isOn = data.isSelected
        tintColor = data.tintColor
        selectedTintColor = data.selectedTintColor
        swatchColor = data.bgColor
        badgeText = data.badgeText
        sfSymbol = data.sfSymbol
        tooltipText = data.tooltip
        hasContextMenu = data.hasContextMenu
        isDisabled = data.isDisabled
        if case .micAudio = action {
            // Preserve the live mic meter while this reused view is still the
            // mic button.
        } else {
            micLevel = 0
        }
        // Only the move button uses onMouseDown for synchronous drag tracking.
        // Reset it when a reused slot changes meaning; OverlayView assigns it
        // again to the current move button after updating the strip.
        onMouseDown = nil
        onDisabledClick = nil
        dragForwardTarget = nil
        forwardingDrag = false
        isPressed = false
        needsDisplay = true
    }

    /// 键盘触发对应按钮时闪一下（0.45s）。连续按同一个键会续期而不是叠加。
    func flash(duration: TimeInterval = 0.45) {
        flashToken &+= 1
        let token = flashToken
        isFlashing = true
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.flashToken == token else { return }
            self.isFlashing = false
            self.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        // Background
        let bg: NSColor
        if isPressed {
            bg = ToolbarLayout.accentColor.withAlphaComponent(0.6)
        } else if isFlashing && !isOn {
            bg = ToolbarLayout.accentColor.withAlphaComponent(0.35)
        } else if isOn {
            bg = ToolbarLayout.accentColor
        } else if isHovered {
            bg = ToolbarLayout.iconColor.withAlphaComponent(0.12)
        } else {
            bg = NSColor.clear
        }
        bg.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Self.radius, yRadius: Self.radius).fill()
        if isFlashing {
            // 已经点亮（isOn）的按钮底色本来就是强调色，描边改用白色才看得见
            (isOn ? NSColor.white.withAlphaComponent(0.9) : ToolbarLayout.accentColor).setStroke()
            let ring = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75),
                                    xRadius: Self.radius, yRadius: Self.radius)
            ring.lineWidth = 1.5
            ring.stroke()
        }

        // Mic level fill — green bar rising from the bottom inside the button
        if micLevel > 0.001 {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: bounds, xRadius: Self.radius, yRadius: Self.radius).addClip()
            let fillH = bounds.height * CGFloat(min(micLevel, 1.0))
            let fillRect = NSRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: fillH)
            NSColor.systemGreen.withAlphaComponent(0.45).setFill()
            fillRect.fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        // Color swatch
        if let swatch = swatchColor {
            let inset: CGFloat = 6
            let r = bounds.insetBy(dx: inset, dy: inset)
            swatch.setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            ToolbarLayout.iconColor.withAlphaComponent(0.4).setStroke()
            let border = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
            border.lineWidth = 0.5
            border.stroke()
            if let badge = badgeText { drawBadge(badge, swatch: swatch, in: r) }
            return
        }

        // SF Symbol or custom icon (static cache survives toolbar rebuilds)
        guard let name = sfSymbol else { return }
        let currentIsOn = isOn
        if cachedIcon == nil || cachedIconIsOn != currentIsOn {
            var color = currentIsOn ? (selectedTintColor ?? ToolbarLayout.iconColor) : tintColor
            if isDisabled { color = color.withAlphaComponent(0.32) }
            let key = Self.cacheKey(name: name, isOn: currentIsOn, color: color)
            if let cached = Self.iconCache[key] {
                cachedIcon = cached
                cachedIconIsOn = currentIsOn
            } else {
                let img: NSImage?
                if name == "_custom.moveblock" {
                    img = Self.moveBlockIcon(color: color)
                } else if name == "_custom.checkerboard" {
                    img = Self.checkerboardIcon(color: color)
                } else if name == "_custom.text" {
                    img = Self.textIcon(color: color)
                } else {
                    let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                    if let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                            .withSymbolConfiguration(cfg) {
                        img = NSImage(size: symbol.size, flipped: false) { r in
                            symbol.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1.0)
                            color.setFill()
                            r.fill(using: .sourceAtop)
                            return true
                        }
                    } else {
                        img = nil
                    }
                }
                if let img = img {
                    img.lockFocus(); img.unlockFocus()
                    Self.iconCache[key] = img
                    cachedIcon = img
                    cachedIconIsOn = currentIsOn
                }
            }
        }
        if let icon = cachedIcon {
            let x = bounds.midX - icon.size.width / 2
            let y = bounds.midY - icon.size.height / 2
            icon.draw(at: NSPoint(x: x, y: y), from: .zero, operation: .sourceOver, fraction: 1.0)
        }

        // Context menu triangle
        if hasContextMenu {
            let s: CGFloat = 4
            let path = NSBezierPath()
            path.move(to: NSPoint(x: bounds.maxX - s - 3, y: bounds.minY + 3))
            path.line(to: NSPoint(x: bounds.maxX - 3, y: bounds.minY + 3))
            path.line(to: NSPoint(x: bounds.maxX - 3, y: bounds.minY + 3 + s))
            path.close()
            ToolbarLayout.iconColor.withAlphaComponent(0.4).setFill()
            path.fill()
        }
    }

    /// 色块右下角的小数字：底色按色块明度反转，白/黄/黑上也读得清。
    private func drawBadge(_ text: String, swatch: NSColor, in swatchRect: NSRect) {
        let d: CGFloat = 9.5
        let badge = NSRect(x: swatchRect.maxX - d + 1, y: swatchRect.minY - 1, width: d, height: d)
        let rgb = swatch.usingColorSpace(.sRGB) ?? .black
        let lum = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
        let darkSwatch = lum < 0.55
        (darkSwatch ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0.08, alpha: 0.86)).setFill()
        NSBezierPath(ovalIn: badge).fill()
        (darkSwatch ? NSColor(white: 0, alpha: 0.35) : NSColor(white: 1, alpha: 0.45)).setStroke()
        let ring = NSBezierPath(ovalIn: badge.insetBy(dx: 0.5, dy: 0.5))
        ring.lineWidth = 0.5
        ring.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 7, weight: .bold),
            .foregroundColor: darkSwatch ? NSColor(white: 0.08, alpha: 1) : NSColor(white: 1, alpha: 1),
        ]
        let str = text as NSString
        let size = str.size(withAttributes: attrs)
        str.draw(at: NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2 + 0.5),
                 withAttributes: attrs)
    }

    // MARK: - Events

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = trackingArea { removeTrackingArea(ta) }
        // `.activeAlways` (not `.activeInActiveApp`): macshot is a menu-bar
        // LSUIElement app and the toolbars can live in non-activating panels
        // (Liquid Glass chrome). With `.activeInActiveApp`, mouseExited wouldn't
        // fire when the app isn't frontmost, leaving a previous button stuck in
        // its hover state when moving to another.
        trackingArea = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(trackingArea!)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Toolbar buttons always show the arrow cursor, overriding the overlay's
    // crosshair / hidden drawing-cursor that would otherwise bleed through.
    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }

    private var owningStrip: ToolbarStripView? {
        superview as? ToolbarStripView ?? superview?.superview as? ToolbarStripView
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.arrow.set()
        if isDisabled { setHovered(false); return }
        guard owningStrip?.suppressesHover != true else {
            setHovered(false)
            return
        }
        guard suppressHoverStartPoint == nil else {
            setHovered(false)
            return
        }
        // Robustly clear any sibling that AppKit failed to send mouseExited to
        // (common in non-activating glass chrome panels) so only one button is
        // ever hovered.
        owningStrip?.clearHover(except: self)
        setHovered(true)
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.arrow.set()
        guard owningStrip?.suppressesHover != true else {
            setHovered(false)
            return
        }
        if let start = suppressHoverStartPoint {
            let now = NSEvent.mouseLocation
            let dx = now.x - start.x
            let dy = now.y - start.y
            // AppKit can synthesize a mouseMoved/entered pass at the same
            // location after a toolbar drag loop unwinds. Keep hover suppressed
            // until the pointer actually moves away from the release point.
            guard dx * dx + dy * dy >= 9 else {
                setHovered(false)
                return
            }
            suppressHoverStartPoint = nil
        }
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            owningStrip?.clearHover(except: self)
            setHovered(true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        suppressHoverStartPoint = nil
        setHovered(false)
    }

    /// Externally force the hover state (used by the strip to clear stale hovers).
    func setHovered(_ hovered: Bool) {
        guard isHovered != hovered else { return }
        isHovered = hovered
        needsDisplay = true
        onHover?(action, hovered)
    }

    func clearInteractionState(
        suppressHoverUntilMouseMoved suppress: Bool = false,
        clearPressed: Bool = true
    ) {
        suppressHoverStartPoint = suppress ? NSEvent.mouseLocation : nil
        forwardingDrag = false
        if clearPressed {
            isPressed = false
        }
        setHovered(false)
        needsDisplay = true
    }

    private var forwardingDrag = false
    /// The view that should receive forwarded drag events (set by onMouseDown handler).
    var dragForwardTarget: NSView?

    override func mouseDown(with event: NSEvent) {
        if isDisabled { onDisabledClick?(); return }
        isPressed = true; needsDisplay = true
        if onMouseDown != nil {
            onMouseDown?(action)
            if dragForwardTarget != nil {
                forwardingDrag = true
            }
            return
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if forwardingDrag, let target = dragForwardTarget {
            target.mouseDragged(with: event)
            return
        }
    }

    override func mouseUp(with event: NSEvent) {
        if isDisabled { isPressed = false; needsDisplay = true; return }
        let wasPressed = isPressed
        isPressed = false; needsDisplay = true
        if forwardingDrag, let target = dragForwardTarget {
            forwardingDrag = false
            target.mouseUp(with: event)
            return
        }
        forwardingDrag = false
        if wasPressed && bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?(action)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?(action, self)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    // MARK: - Custom icons

    /// Bold "T" like WeChat's text tool. SF Symbol "textformat" is locale-sensitive
    /// and renders as a CJK glyph on Chinese/Japanese systems.
    private static func textIcon(color: NSColor) -> NSImage {
        let size: CGFloat = 16
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 17, weight: .bold),
                .foregroundColor: color,
            ]
            let text = NSAttributedString(string: "T", attributes: attrs)
            let textSize = text.size()
            text.draw(at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2))
            return true
        }
    }

    /// 「移动截图」：虚线框（= 取景框）+ 实心箭头（= 整块搬走）。
    /// 用现成 SF Symbol 容易跟「打开图片」「导出」混淆，这里自己画。
    private static func moveBlockIcon(color: NSColor) -> NSImage {
        let size: CGFloat = 17
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let frame = NSRect(x: 1.5, y: 1.5, width: size - 3, height: size - 3)
            let p = NSBezierPath(roundedRect: frame, xRadius: 2.6, yRadius: 2.6)
            p.lineWidth = 1.05
            p.setLineDash([2.9, 2.1], count: 2, phase: 0)
            color.withAlphaComponent(0.7).setStroke()
            p.stroke()

            let c = NSPoint(x: size / 2, y: size / 2)
            let shaft = NSBezierPath()
            shaft.lineWidth = 1.5
            shaft.lineCapStyle = .round
            shaft.move(to: NSPoint(x: c.x - 3.6, y: c.y))
            shaft.line(to: NSPoint(x: c.x + 2.8, y: c.y))
            color.setStroke()
            shaft.stroke()

            let head = NSBezierPath()
            head.move(to: NSPoint(x: c.x + 4.6, y: c.y))
            head.line(to: NSPoint(x: c.x + 2.0, y: c.y + 2.0))
            head.line(to: NSPoint(x: c.x + 2.0, y: c.y - 2.0))
            head.close()
            color.setFill()
            head.fill()
            return true
        }
    }

    /// Generate a checkerboard icon matching the style of SF Symbols, tinted with the given color.
    /// The result is a rounded square with a 4x4 checkerboard pattern.
    private static func checkerboardIcon(color: NSColor) -> NSImage {
        let size: CGFloat = 16
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            let cornerRadius: CGFloat = 3
            let cellSize = size / 4
            let clip = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: size, height: size),
                                    xRadius: cornerRadius, yRadius: cornerRadius)
            clip.addClip()

            for row in 0..<4 {
                for col in 0..<4 {
                    let isDark = (row + col) % 2 == 0
                    if isDark {
                        color.setFill()
                    } else {
                        color.withAlphaComponent(0.35).setFill()
                    }
                    let cellRect = NSRect(x: CGFloat(col) * cellSize, y: CGFloat(row) * cellSize,
                                          width: cellSize, height: cellSize)
                    cellRect.fill()
                }
            }
            return true
        }
        return img
    }
}
