import AppKit

/// 轻量提示条：一行字浮在屏上，1.6 秒后自己淡出。
///
/// 只用在「操作确实生效了，但屏幕上几乎看不出变化」的场合（比如一键关掉 N 个预览），
/// 不抢焦点、不响应鼠标、不加任何遮挡背景。
final class InfoHUDController {
    static let shared = InfoHUDController()

    private var panel: NSPanel?
    private var dismissTask: DispatchWorkItem?

    private init() {}

    func show(_ text: String, on screen: NSScreen? = nil) {
        guard !text.isEmpty else { return }
        dismissTask?.cancel()
        closePanel()

        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let paddingH: CGFloat = 16
        let height: CGFloat = 34
        let size = NSSize(width: ceil(textSize.width) + paddingH * 2, height: height)

        let target = screen
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.preferred
        let visible = target?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(),
                             y: visible.minY + 96)

        let panel = NSPanel(contentRect: NSRect(origin: origin, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.wantsLayer = true
        container.layer?.cornerRadius = height / 2
        container.layer?.cornerCurve = .continuous
        container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor

        let label = NSTextField(labelWithString: text)
        label.font = font
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: paddingH,
                             y: (height - textSize.height) / 2,
                             width: size.width - paddingH * 2,
                             height: textSize.height)
        container.addSubview(label)
        panel.contentView = container

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        self.panel = panel

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }

        let task = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.28
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                self?.closePanel()
            })
        }
        dismissTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: task)
    }

    private func closePanel() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}
