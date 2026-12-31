import AppKit

/// 快捷键页顶部的细位置指示条：左端是「页面最上面」，右端是「页面最下面」。
/// `visibleFraction` 决定滑块长度（一屏能看到多少），`progress` 决定滑块位置（现在滚到哪）。
/// 只有 4pt 高，作为分段控件旁边的一条安静提示，不遮挡任何内容。
final class ShortcutScrollIndicator: NSView {
    var progress: CGFloat = 0 {
        didSet { if progress != oldValue { needsDisplay = true } }
    }

    /// 0 表示「还没量出比例」或「内容不足一屏」，此时整条不绘制。
    var visibleFraction: CGFloat = 0 {
        didSet { if visibleFraction != oldValue { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard bounds.width > 0, visibleFraction > 0 else { return }
        let barHeight = min(5, bounds.height)
        let trackY = (bounds.height - barHeight) / 2
        let radius = barHeight / 2

        let track = NSRect(x: 0, y: trackY, width: bounds.width, height: barHeight)
        NSColor.quaternaryLabelColor.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()

        let fraction = min(1, max(0, visibleFraction))
        let thumbWidth = max(20, bounds.width * fraction)
        let maxX = bounds.width - thumbWidth
        let x = maxX * min(1, max(0, progress))
        let thumb = NSRect(x: x, y: trackY, width: thumbWidth, height: barHeight)
        NSColor.controlAccentColor.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: thumb, xRadius: radius, yRadius: radius).fill()
    }
}
