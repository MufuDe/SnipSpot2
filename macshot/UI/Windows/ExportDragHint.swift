import AppKit

/// 把浮窗拖出去「当文件」时，光标旁跟一个小标签，说明「拖到目标位置松手」。
/// 和甩掉的蓝色边缘光带是两套语言：一个在屏幕边缘、一个跟着光标，第一眼就分得清。
/// 纯提示层——不吃鼠标事件、不进 Dock/窗口列表、不抢焦点。
final class ExportDragHint {

    static let shared = ExportDragHint()

    private var panel: NSPanel?
    private var timer: Timer?

    private static let size = NSSize(width: 176, height: 30)

    func show(text: String) {
        hide()

        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered,
                        defer: false)
        // 拖拽拖影在 kCGDraggingWindowLevel(500) 上，提示要压在它、也要压在别的 app 窗口上方。
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.draggingWindow)) + 2)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.animationBehavior = .none

        let container = NSView(frame: NSRect(origin: .zero, size: Self.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.74).cgColor
        container.layer?.cornerRadius = 9
        container.layer?.masksToBounds = true

        let tf = NSTextField(labelWithString: text)
        tf.alignment = .center
        tf.textColor = .white
        tf.font = .systemFont(ofSize: 12, weight: .medium)
        tf.frame = NSRect(x: 10, y: 6, width: Self.size.width - 20, height: 18)
        container.addSubview(tf)
        p.contentView = container

        panel = p
        moveToCursor()
        p.orderFrontRegardless()

        // 拖拽会话会把主线程的 runloop 切到 event tracking mode，
        // 定时器必须挂 .common 才继续走，否则标签会停在中途不再跟手。
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.moveToCursor()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// 光标右下偏一点：拖影盖在光标上，标签挪开才不打架。
    private func moveToCursor() {
        guard let panel else { return }
        let cur = NSEvent.mouseLocation
        panel.setFrameOrigin(NSPoint(x: cur.x + 18, y: cur.y - Self.size.height - 12))
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
