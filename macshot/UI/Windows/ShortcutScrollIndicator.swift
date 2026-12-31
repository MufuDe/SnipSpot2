import AppKit


/// 快捷键页顶部的细位置指示条：左端是「页面最上面」，右端是「页面最下面」。
/// `visibleFraction` 决定滑块长度（一屏能看到多少），`progress` 决定滑块位置（现在滚到哪）。
/// 除了看，还能点/拖：用户按住轨道或滑块时通过 `onSeek` 回传目标进度，由外部真正去滚动。
final class ShortcutScrollIndicator: NSView {
    var progress: CGFloat = 0 {
        didSet { if progress != oldValue { needsDisplay = true } }
    }

    /// 0 表示「还没量出比例」或「内容不足一屏」，此时整条不绘制、也不接受点击。
    var visibleFraction: CGFloat = 0 {
        didSet {
            if visibleFraction != oldValue {
                needsDisplay = true
                window?.invalidateCursorRects(for: self)
            }
        }
    }

    /// 用户点轨道或拖滑块时回调目标进度（0 = 顶部，1 = 底部）。
    var onSeek: ((CGFloat) -> Void)?

    private var isDragging = false
    /// 正在被鼠标按住拖动时，外部不要回写 progress，否则滑块会跟手感打架。
    var isTracking: Bool { isDragging }
    /// 按下时鼠标相对滑块左边缘的偏移，拖动时保持这个相对位置，手感才不跳。
    private var dragOffset: CGFloat = 0

    override var isFlipped: Bool { true }

    override func resetCursorRects() {
        guard visibleFraction > 0 else { return }
        addCursorRect(bounds, cursor: .pointingHand)
    }

    // MARK: - 几何

    private var barHeight: CGFloat { min(5, bounds.height) }

    private func thumbRect() -> NSRect {
        guard bounds.width > 0 else { return .zero }
        let barHeight = self.barHeight
        let trackY = (bounds.height - barHeight) / 2
        let fraction = min(1, max(0, visibleFraction))
        let thumbWidth = max(20, bounds.width * fraction)
        let maxX = bounds.width - thumbWidth
        let x = maxX * min(1, max(0, progress))
        return NSRect(x: x, y: trackY, width: thumbWidth, height: barHeight)
    }

    /// 鼠标 x 映射成进度时要扣掉滑块自身宽度，这样「滑块中心跟手」。
    private func progressForMouseCentered(at x: CGFloat) -> CGFloat {
        let thumbWidth = thumbRect().width
        let maxX = bounds.width - thumbWidth
        guard maxX > 1 else { return 0 }
        return min(1, max(0, (x - thumbWidth / 2) / maxX))
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard bounds.width > 0, visibleFraction > 0 else { return }
        let barHeight = self.barHeight
        let radius = barHeight / 2

        let track = NSRect(x: 0, y: (bounds.height - barHeight) / 2, width: bounds.width, height: barHeight)
        NSColor.quaternaryLabelColor.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()

        NSColor.controlAccentColor.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: thumbRect(), xRadius: radius, yRadius: radius).fill()
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        guard visibleFraction > 0, let onSeek else { return super.mouseDown(with: event) }
        let point = convert(event.locationInWindow, from: nil)
        let thumb = thumbRect()
        if point.x >= thumb.minX, point.x <= thumb.maxX {
            // 抓在滑块上：保持抓取点相对位置，拖动时不跳。
            dragOffset = point.x - thumb.minX
        } else {
            // 点在轨道空白处：滑块直接过来，接着还能继续拖。
            dragOffset = thumb.width / 2
            progress = progressForMouseCentered(at: point.x)
            onSeek(progress)
        }
        isDragging = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, let onSeek else { return }
        let point = convert(event.locationInWindow, from: nil)
        let maxX = max(1, bounds.width - thumbRect().width)
        progress = min(1, max(0, (point.x - dragOffset) / maxX))
        onSeek(progress)
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
    }
}
