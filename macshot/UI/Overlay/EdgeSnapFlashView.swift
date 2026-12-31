//
//  EdgeSnapFlashView.swift
//  macshot
//
//  选区「贴到屏幕边」时闪一下的细线。
//  触控板能感觉到吸附（NSHapticFeedbackManager），外接鼠标的用户没有任何反馈，
//  所以吸住的那一瞬间在贴住的那条边闪一道 2pt 的双色短高亮（橙边 + 白芯），180ms 淡出。
//  自己不做 hitTest，绝不挡鼠标。
//

import AppKit

final class EdgeSnapFlashView: NSView {

    static let thickness: CGFloat = 2

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true
        autoresizingMask = []
        alphaValue = 0
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        isHidden = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        // 外层橙线：在压暗的画面上给出「这里吸住了」的第一眼信号。
        NSColor.systemOrange.withAlphaComponent(0.95).setFill()
        NSBezierPath(rect: bounds).fill()

        // 内芯白线（1pt，居中）：和 0.6.61 实测的坑有关 —— 纯橙线在深色壁纸上
        // 和压暗层差值太小（叠加后只剩 (235,179,115)），看起来像没闪。
        // 白芯 + 橙边的双色线在深色、浅色、彩色壁纸下都能保持对比度。
        let inset = max(0.5, min(bounds.width, bounds.height) / 4)
        let core: NSRect
        if bounds.width <= bounds.height {
            core = NSRect(x: bounds.minX + inset,
                          y: bounds.minY,
                          width: max(1, bounds.width - inset * 2),
                          height: bounds.height)
        } else {
            core = NSRect(x: bounds.minX,
                          y: bounds.minY + inset,
                          width: bounds.width,
                          height: max(1, bounds.height - inset * 2))
        }
        NSColor.white.withAlphaComponent(0.95).setFill()
        NSBezierPath(rect: core).fill()
    }

    /// 在指定区域闪一下，然后自己隐藏。
    /// 连续吸附时先取消上一段动画，避免 alpha 叠成半透明。
    func flash(in rect: NSRect, duration: TimeInterval = 0.18) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0
            ctx.allowsImplicitAnimation = false
            self.animator().alphaValue = 0
        })
        frame = rect
        isHidden = false
        alphaValue = 1
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.isHidden = true
        })
    }
}
