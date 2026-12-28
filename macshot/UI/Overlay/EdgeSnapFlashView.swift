//
//  EdgeSnapFlashView.swift
//  macshot
//
//  选区「贴到屏幕边」时闪一下的细线。
//  触控板能感觉到吸附（NSHapticFeedbackManager），外接鼠标的用户没有任何反馈，
//  所以吸住的那一瞬间在贴住的那条边闪一道 2pt 的短高亮，180ms 淡出。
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
        NSColor.systemOrange.withAlphaComponent(0.95).setFill()
        NSBezierPath(rect: bounds).fill()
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
