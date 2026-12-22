import Cocoa

/// 独立取色器：不截图、不框选区，摄像头一样跟着鼠标走，点一下就复制并退出。
///
/// 实现上每块屏幕一个透明窗口（`.nonactivatingPanel`，层级跟截图覆盖层一致），
/// 取色直接读 **窗口下面** 的实时画面，所以拖动窗口/播视频都能吸到当下的颜色。
@MainActor
final class StandaloneColorPicker {

    static let shared = StandaloneColorPicker()

    private var windows: [NSWindow] = []
    private var views: [ColorPickView] = []
    private var keyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var pollTimer: Timer?
    /// 退出后把焦点还给原来的前台 App，别让用户莫名回到一个空窗口的 SnipSpot2。
    private var previousApp: NSRunningApplication?

    var isActive: Bool { !windows.isEmpty }

    func show() {
        guard !isActive else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        for screen in NSScreen.screens {
            let window = ColorPickPanelWindow(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false)
            window.level = NSWindow.Level(257)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.acceptsMouseMovedEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none

            let view = ColorPickView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.onPick = { [weak self] hex in
                let text = Self.formatted(hex: hex)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                Self.flashToast(String(format: L("Copied %@"), text))
                self?.dismiss()
            }
            view.onCancel = { [weak self] in self?.dismiss() }
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
            views.append(view)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }  // Esc
            self?.dismiss()
            return nil
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }
            Task { @MainActor in self?.dismiss() }
        }
        NSApp.activate(ignoringOtherApps: false)
        windows.first?.makeKey()
        if let point = Self.currentMousePoint(), let target = windowContaining(point) {
            target.makeKey()
        }
        // 用轮询读硬件鼠标位置：非激活面板的 mouseMoved 不保证送达，
        // 之前实测过「十字线和放大镜停在打开瞬间的位置不动」。
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollMouse() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        pollMouse()
    }

    /// 每帧同步一次硬件鼠标位置到对应那块屏幕的视图。
    private func pollMouse() {
        guard isActive else { return }
        let location = NSEvent.mouseLocation
        for (index, window) in windows.enumerated() where index < views.count {
            let view = views[index]
            if window.frame.contains(location) {
                view.updateFromScreenPoint(location)
            } else if view.hasCursor {
                view.clearCursor()
            }
        }
    }

    func dismiss() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let globalKeyMonitor { NSEvent.removeMonitor(globalKeyMonitor) }
        globalKeyMonitor = nil
        pollTimer?.invalidate()
        pollTimer = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        views.removeAll()
        if let previousApp, previousApp.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp.activate()
        }
        previousApp = nil
    }

    private func windowContaining(_ point: NSPoint) -> NSWindow? {
        windows.first { $0.frame.contains(point) } ?? windows.first
    }

    static func currentMousePoint() -> NSPoint? { NSEvent.mouseLocation }

    /// 按设置里选的格式（Hex / RGB / HSL）拼字串。这里只有 hex，先转成 NSColor。
    private static func formatted(hex: String) -> String {
        let color = NSColor(hexString: hex) ?? .black
        return ToolOptionsRowView.copyString(
            for: color, hex: hex, format: ToolOptionsRowView.sampledCopyFormat)
    }

    private static func flashToast(_ text: String) {
        guard let screen = NSScreen.main else { return }
        let toast = NSTextField(labelWithString: text)
        toast.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        toast.textColor = .white
        toast.alignment = .center
        toast.wantsLayer = true
        toast.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
        toast.layer?.cornerRadius = 8
        toast.sizeToFit()
        var frame = toast.frame.insetBy(dx: -14, dy: -8)
        frame.origin = NSPoint(
            x: screen.frame.midX - frame.width / 2,
            y: screen.frame.midY - frame.height / 2)
        toast.frame = frame

        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.level = NSWindow.Level(258)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.contentView = toast
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { panel.orderOut(nil) }
    }
}

private final class ColorPickPanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// 单块屏幕上的取色视图：放大镜 + 十字线 + 色值胶囊。
final class ColorPickView: NSView {

    var onPick: ((String) -> Void)?
    var onCancel: (() -> Void)?

    /// 放大镜覆盖的画面宽度（点），奇数保证中心正好对准一个像素。
    private let sampleSpan: CGFloat = 15
    private let magnifierSize: CGFloat = 120
    private(set) var cursorPoint: NSPoint = .zero
    private(set) var hasCursor = false
    private var sampledHex: String = "#000000"
    private var sampledColor: NSColor = .black
    private var magnified: CGImage?
    private var trackingArea: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
        window?.makeFirstResponder(self)
    }

    func refreshSampling() {
        if let point = StandaloneColorPicker.currentMousePoint() {
            updateFromScreenPoint(point)
        }
    }

    /// 直接从全局坐标（屏幕坐标，原点左下）驱动刷新，不依赖 mouseMoved 事件。
    func updateFromScreenPoint(_ screenPoint: NSPoint) {
        guard let window else { return }
        let inWindow = window.convertPoint(fromScreen: screenPoint)
        let local = convert(inWindow, from: nil)
        if hasCursor, local == cursorPoint { return }
        update(pointInWindow: local)
    }

    func clearCursor() {
        guard hasCursor else { return }
        hasCursor = false
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        update(pointInWindow: convert(event.locationInWindow, from: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        update(pointInWindow: convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) {
        update(pointInWindow: convert(event.locationInWindow, from: nil))
        onPick?(sampledHex)
    }

    override func rightMouseDown(with event: NSEvent) { onCancel?() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() } else { super.keyDown(with: event) }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseExited(with event: NSEvent) {
        // 鼠标跨屏时另一块屏幕的视图会接手，这里只清掉本屏的绘制
        hasCursor = false
        needsDisplay = true
    }

    private func update(pointInWindow: NSPoint) {
        cursorPoint = pointInWindow
        hasCursor = true
        guard let window else { return }
        let screenPoint = window.convertPoint(toScreen: pointInWindow)
        let mainHeight = NSScreen.screens.first?.frame.maxY ?? 0
        // CG 全局坐标系：原点在主屏左上角，y 向下。
        let cgX = screenPoint.x
        let cgY = mainHeight - screenPoint.y

        let half = Int((sampleSpan - 1) / 2)
        let rect = CGRect(
            x: (cgX - CGFloat(half)).rounded(.down),
            y: (cgY - CGFloat(half)).rounded(.down),
            width: sampleSpan, height: sampleSpan)
        let windowNumber = CGWindowID(window.windowNumber)

        if let region = CGWindowListCreateImage(
            rect, .optionOnScreenBelowWindow, windowNumber, [.bestResolution])
        {
            magnified = region
            let px = min(region.width - 1, max(0, region.width / 2))
            let py = min(region.height - 1, max(0, region.height / 2))
            if let sampled = PixelReader.color(from: region, x: px, y: py) {
                sampledHex = sampled.hex
                sampledColor = sampled.color
            }
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard hasCursor else { return }

        let radius = magnifierSize / 2
        // 放大镜默认放在光标右下方，靠近屏幕边缘时翻到另一侧
        var center = NSPoint(x: cursorPoint.x + radius + 26, y: cursorPoint.y - radius - 26)
        if center.x + radius > bounds.maxX - 8 { center.x = cursorPoint.x - radius - 26 }
        if center.y - radius < bounds.minY + 8 { center.y = cursorPoint.y + radius + 26 }
        let box = NSRect(
            x: center.x - radius, y: center.y - radius,
            width: magnifierSize, height: magnifierSize)

        // 十字线：先画深色再画浅色，浅底深底都能看见
        let cross = NSBezierPath()
        cross.move(to: NSPoint(x: 0, y: cursorPoint.y))
        cross.line(to: NSPoint(x: bounds.maxX, y: cursorPoint.y))
        cross.move(to: NSPoint(x: cursorPoint.x, y: 0))
        cross.line(to: NSPoint(x: cursorPoint.x, y: bounds.maxY))
        NSColor.black.withAlphaComponent(0.35).setStroke()
        cross.lineWidth = 1.5
        cross.stroke()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        cross.lineWidth = 0.5
        cross.stroke()

        // 放大镜底
        let clip = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.9).setFill()
        clip.fill()
        if let magnified {
            NSGraphicsContext.current?.saveGraphicsState()
            clip.addClip()
            NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage: magnified, size: box.size).draw(in: box)
            NSGraphicsContext.current?.restoreGraphicsState()
            // 中心像素的取景框
            let cellW = box.width / CGFloat(magnified.width)
            let cellH = box.height / CGFloat(magnified.height)
            let cellRect = NSRect(
                x: box.midX - cellW / 2, y: box.midY - cellH / 2, width: cellW, height: cellH)
            NSColor.white.setStroke()
            let cell = NSBezierPath(rect: cellRect)
            cell.lineWidth = 1.5
            cell.stroke()
        }
        // 描边也走两色：放大镜里常常是浅色画面，白边在浅底上会消失
        let ring = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.45).setStroke()
        ring.lineWidth = 2
        ring.stroke()
        NSColor.white.withAlphaComponent(0.85).setStroke()
        ring.lineWidth = 0.8
        ring.stroke()

        // 色值胶囊
        drawReadout(below: box, near: center)
    }

    private func drawReadout(below box: NSRect, near center: NSPoint) {
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .medium)
        let hintFont = NSFont.systemFont(ofSize: 10, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: hintFont, .foregroundColor: NSColor.white.withAlphaComponent(0.5),
        ]
        let hexSize = (sampledHex as NSString).size(withAttributes: attrs)
        let hint = L("Click to copy · Esc to cancel")
        let hintSize = (hint as NSString).size(withAttributes: hintAttrs)

        let pad: CGFloat = 8
        let swatch: CGFloat = 18
        let gap: CGFloat = 7
        let width = pad + swatch + gap + max(hexSize.width, hintSize.width) + pad
        let height = pad + hexSize.height + 3 + hintSize.height + pad
        var rect = NSRect(
            x: box.midX - width / 2, y: box.minY - height - 8, width: width, height: height)
        if rect.minY < bounds.minY + 6 { rect.origin.y = box.maxY + 8 }

        NSColor.black.withAlphaComponent(0.9).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()

        let swatchRect = NSRect(
            x: rect.minX + pad, y: rect.midY - swatch / 2, width: swatch, height: swatch)
        sampledColor.setFill()
        NSBezierPath(roundedRect: swatchRect, xRadius: 4, yRadius: 4).fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        let border = NSBezierPath(roundedRect: swatchRect, xRadius: 4, yRadius: 4)
        border.lineWidth = 0.5
        border.stroke()

        let textX = swatchRect.maxX + gap
        (sampledHex as NSString).draw(
            at: NSPoint(x: textX, y: rect.maxY - pad - hexSize.height), withAttributes: attrs)
        (hint as NSString).draw(
            at: NSPoint(x: textX, y: rect.minY + pad), withAttributes: hintAttrs)
    }
}

/// 单像素读取（独立取色器和截图 overlay 共用同一套算法）。
enum PixelReader {
    static func color(from cgImage: CGImage, x: Int, y: Int) -> (color: NSColor, hex: String)? {
        guard x >= 0, x < cgImage.width, y >= 0, y < cgImage.height else { return nil }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let ctx = CGContext(
                data: nil, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4,
                space: srgb,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(
            cgImage,
            in: CGRect(
                x: -CGFloat(x), y: -(CGFloat(cgImage.height) - 1 - CGFloat(y)),
                width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
        guard let data = ctx.data else { return nil }
        let ptr = data.assumingMemoryBound(to: UInt8.self)
        let a = CGFloat(ptr[3]) / 255
        guard a > 0 else { return nil }
        let r = UInt8(min(255, CGFloat(ptr[0]) / a))
        let g = UInt8(min(255, CGFloat(ptr[1]) / a))
        let b = UInt8(min(255, CGFloat(ptr[2]) / a))
        let hex = String(format: "#%02X%02X%02X", r, g, b)
        let color = NSColor(
            srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        return (color, hex)
    }
}

extension NSColor {
    /// `#RRGGBB` → NSColor（独立取色器按格式复制时用）。
    convenience init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1)
    }
}
