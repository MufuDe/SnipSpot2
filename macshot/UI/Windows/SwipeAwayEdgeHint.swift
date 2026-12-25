import AppKit

/// 把浮窗往屏幕外侧甩掉时，在那一侧屏幕边缘画一条随位移变亮的渐隐光带：
/// 让「往哪边甩、甩到什么程度才算甩出去」看得见，而不是靠猜。
/// 纯提示层——不吃鼠标事件、不进 Dock/窗口列表、不抢焦点。
final class SwipeAwayEdgeHint {

    private var panel: NSPanel?
    private var bandView: BandView?
    private var currentLeft: Bool?
    private var currentScreenFrame: NSRect = .zero

    private static let bandWidth: CGFloat = 92

    /// intensity 0…1：拖动进度，直接当整条光带的透明度用。
    func show(on screen: NSScreen, towardLeft: Bool, intensity: CGFloat) {
        let screenFrame = screen.frame
        let needsNewPanel = panel == nil
            || currentLeft != towardLeft
            || currentScreenFrame != screenFrame
        let x = towardLeft ? screenFrame.minX : screenFrame.maxX - Self.bandWidth
        let frame = NSRect(x: x, y: screenFrame.minY, width: Self.bandWidth, height: screenFrame.height)

        if needsNewPanel {
            panel?.orderOut(nil)
            let p = NSPanel(contentRect: frame,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            p.animationBehavior = .none
            // 透明窗口里的半透明绘制必须走 layer-backed，否则整条光带根本不参与合成（实测什么都不显示）。
            let v = BandView(frame: NSRect(origin: .zero, size: frame.size))
            v.wantsLayer = true
            v.towardLeft = towardLeft
            p.contentView = v
            panel = p
            bandView = v
            currentLeft = towardLeft
            currentScreenFrame = screenFrame
            p.orderFrontRegardless()
        } else if panel?.frame != frame {
            panel?.setFrame(frame, display: true)
        }

        bandView?.intensity = intensity
        panel?.alphaValue = 1
        panel?.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        bandView = nil
        currentLeft = nil
    }

    private final class BandView: NSView {
        var towardLeft = false { didSet { needsDisplay = true } }
        var intensity: CGFloat = 0 { didSet { if intensity != oldValue { needsDisplay = true } } }

        override var isFlipped: Bool { false }

        override func draw(_ dirtyRect: NSRect) {
            let r = bounds
            let i = max(0, min(1, intensity))
            guard r.width > 0, r.height > 0 else { return }

            // 靠外侧强、往屏幕内渐隐：左边缘时最亮在 x=0，右边缘时最亮在 x=maxX。
            // 用带颜色的光而不是纯白：屏幕边缘底下常常就是白底窗口，白光在白底上等于隐形
            //（0.6.45 的白细线、0.6.47 的白胶囊都栽在这上面）。
            let accent = NSColor.systemBlue
            let strong = accent.withAlphaComponent(0.16 + 0.30 * i)
            let clear = accent.withAlphaComponent(0)
            let from = towardLeft ? NSPoint(x: r.minX, y: r.midY) : NSPoint(x: r.maxX, y: r.midY)
            let to = towardLeft ? NSPoint(x: r.maxX, y: r.midY) : NSPoint(x: r.minX, y: r.midY)
            NSGradient(starting: strong, ending: clear)?.draw(from: from, to: to, options: [])

            // 外沿一道细高光，告诉用户「这条线就是出口」。
            let edgeW: CGFloat = 2
            let edgeRect = NSRect(x: towardLeft ? r.minX : r.maxX - edgeW,
                                 y: r.minY, width: edgeW, height: r.height)
            accent.withAlphaComponent(0.42 + 0.38 * i).setFill()
            edgeRect.fill()

            // 中部一个朝外的箭头，越大越清楚。
            let chevronSize: CGFloat = 16 + 10 * i
            let cx = towardLeft ? r.minX + 34 : r.maxX - 34
            let cy = r.midY
            let dir: CGFloat = towardLeft ? -1 : 1
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: NSPoint(x: cx - dir * chevronSize * 0.5, y: cy + chevronSize * 0.5))
            path.line(to: NSPoint(x: cx + dir * chevronSize * 0.5, y: cy))
            path.line(to: NSPoint(x: cx - dir * chevronSize * 0.5, y: cy - chevronSize * 0.5))
            // 箭头先描一道深色底、再描白线：白底和深底上都看得清。
            path.lineWidth = 5
            NSColor.black.withAlphaComponent(0.16 + 0.12 * i).setStroke()
            path.stroke()
            path.lineWidth = 2.5
            NSColor.white.withAlphaComponent(0.7 + 0.3 * i).setStroke()
            path.stroke()
        }
    }
}
