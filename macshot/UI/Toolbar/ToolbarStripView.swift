import Cocoa

/// Real NSView container for a row (horizontal) or column (vertical) of ToolbarButtonViews.
/// Dark rounded background matching the existing toolbar look.
class ToolbarStripView: NSView {

    enum Orientation { case horizontal, vertical }

    let orientation: Orientation
    private(set) var buttonViews: [ToolbarButtonView] = []
    /// 与按钮数据一一对应的视图（含分组分隔线），用于判断是否需要重建。
    private(set) var itemViews: [NSView] = []
    /// 分隔条占的槽位宽度
    static let dividerSlot: CGFloat = 9
    /// Set to true in editor mode so gap clicks pass through to the image beneath.
    var passesThrough = false
    /// Suppress hover visuals/callbacks while a toolbar-initiated drag is moving
    /// the whole toolbar panel under the cursor.
    var suppressesHover = false {
        didSet {
            if suppressesHover {
                for bv in buttonViews { bv.setHovered(false) }
            }
        }
    }

    var onClick: ((ToolbarButtonAction) -> Void)?
    var onRightClick: ((ToolbarButtonAction, NSView) -> Void)?
    var onHover: ((ToolbarButtonAction, Bool) -> Void)?

    private let padding: CGFloat = 4
    private let spacing: CGFloat = 2

    init(orientation: Orientation) {
        self.orientation = orientation
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Strip-level tracking area: clears all button hovers when the cursor leaves
    /// the whole strip (covers the case where AppKit drops the last button's
    /// mouseExited in a non-activating panel).
    private var stripTracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = stripTracking { removeTrackingArea(ta) }
        let ta = NSTrackingArea(rect: bounds,
                                options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways],
                                owner: self, userInfo: nil)
        addTrackingArea(ta)
        stripTracking = ta
    }
    override func mouseEntered(with event: NSEvent) { NSCursor.arrow.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.arrow.set() }
    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }
    override func mouseExited(with event: NSEvent) {
        clearInteractionState(clearPressed: !suppressesHover)
    }

    /// Rebuild buttons from ToolbarButton data.
    func setButtons(_ buttons: [ToolbarButton]) {
        for bv in buttonViews { bv.removeFromSuperview() }
        for v in itemViews where !(v is ToolbarButtonView) { v.removeFromSuperview() }
        buttonViews.removeAll()
        itemViews.removeAll()

        for data in buttons {
            if data.isDivider {
                let divider = ToolbarDividerView(orientation: orientation)
                addSubview(divider)
                itemViews.append(divider)
                continue
            }
            let bv = ToolbarButtonView(action: data.action, sfSymbol: data.sfSymbol, tooltip: data.tooltip)
            bv.isOn = data.isSelected
            bv.tintColor = data.tintColor
            bv.selectedTintColor = data.selectedTintColor
            bv.swatchColor = data.bgColor
            bv.badgeText = data.badgeText
            bv.hasContextMenu = data.hasContextMenu
            bv.isDisabled = data.isDisabled
            bv.onClick = { [weak self] action in self?.onClick?(action) }
            bv.onRightClick = { [weak self] action, view in self?.onRightClick?(action, view) }
            bv.onHover = { [weak self] action, hovered in self?.onHover?(action, hovered) }
            addSubview(bv)
            buttonViews.append(bv)
            itemViews.append(bv)
        }
        layoutButtons()
    }

    /// Clear hover on every button except `keep`. Called when a button is
    /// entered, to defensively reset any sibling AppKit failed to send
    /// mouseExited to (happens in non-activating glass chrome panels).
    func clearHover(except keep: ToolbarButtonView) {
        if suppressesHover { return }
        for bv in buttonViews where bv !== keep { bv.setHovered(false) }
    }

    func clearInteractionState(
        suppressHoverUntilMouseMoved suppress: Bool = false,
        clearPressed: Bool = true
    ) {
        for bv in buttonViews {
            bv.clearInteractionState(
                suppressHoverUntilMouseMoved: suppress,
                clearPressed: clearPressed)
        }
    }

    /// Update button state without rebuilding views.
    func updateState(from buttons: [ToolbarButton]) {
        for (i, data) in buttons.enumerated() where i < itemViews.count {
            guard let bv = itemViews[i] as? ToolbarButtonView, !data.isDivider else { continue }
            bv.configure(with: data)
        }
    }

    private func layoutButtons() {
        let btnSize = ToolbarButtonView.size
        let count = itemViews.count
        guard count > 0 else {
            frame.size = .zero
            return
        }

        // 每个 item 的宽度（横向）/ 高度（纵向）：分隔条只占很窄的槽位
        func itemLength(_ v: NSView) -> CGFloat {
            v is ToolbarDividerView ? Self.dividerSlot : btnSize
        }
        let totalItems = itemViews.reduce(CGFloat(0)) { $0 + itemLength($1) }
        let gaps = CGFloat(max(0, count - 1)) * spacing

        switch orientation {
        case .horizontal:
            frame.size = NSSize(width: totalItems + gaps + padding * 2,
                                height: btnSize + padding * 2)
            var x = padding
            for v in itemViews {
                let len = itemLength(v)
                v.frame = NSRect(x: x, y: padding, width: len, height: btnSize)
                x += len + spacing
            }
        case .vertical:
            frame.size = NSSize(width: btnSize + padding * 2,
                                height: totalItems + gaps + padding * 2)
            var y = frame.size.height - padding
            for v in itemViews {
                let len = itemLength(v)
                v.frame = NSRect(x: padding, y: y - len, width: btnSize, height: len)
                y -= len + spacing
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        ToolbarLayout.bgColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    // Consume clicks on gaps between buttons so they don't fall through to OverlayView.
    // In editor mode (passesThrough), let gap clicks pass through so drawing works
    // over the toolbar area.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        if let result = super.hitTest(point), result !== self { return result }
        if passesThrough { return nil }
        return self
    }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }
}

/// 工具条上的分组分隔线：横向工具条里是一条竖线，纵向工具条里是一条横线。
class ToolbarDividerView: NSView {
    let orientation: ToolbarStripView.Orientation

    init(orientation: ToolbarStripView.Orientation) {
        self.orientation = orientation
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let color = ToolbarLayout.iconColor.withAlphaComponent(0.22)
        color.setFill()
        let thickness: CGFloat = 1
        let inset: CGFloat = 5
        switch orientation {
        case .horizontal:
            // 竖线：贴着槽位居中，上下留白
            let h = max(4, bounds.height - inset * 2)
            NSRect(x: bounds.midX - thickness / 2, y: bounds.midY - h / 2,
                   width: thickness, height: h).fill()
        case .vertical:
            // 横线：左右留白，垂直居中
            let w = max(4, bounds.width - inset * 2)
            NSRect(x: bounds.midX - w / 2, y: bounds.midY - thickness / 2,
                   width: w, height: thickness).fill()
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
