import Cocoa

/// 移动截图 / 移动选区顶到屏幕边时，沿选区那条边画的琥珀色粗线。
/// 用子视图而不是 overlay 的 draw()：overlay 自身绘制在某些窗口层级下不一定可见，
/// 而子视图（工具条、尺寸框、气泡）实测一直可见——0.6.x 里踩过好几次。
/// 一根线不是一个整条：选区的边上压着三个手柄（两角 + 中点），所以按「段」画、绕开手柄，
/// 否则琥珀色会从手柄底下穿过去，看着像手柄被染色了。不吃鼠标事件，纯提示。
final class EdgeLimitLineView: NSView {

    static let thickness: CGFloat = 4

    /// 视图自身坐标系里的若干段（一根边 → 两段：手柄与手柄之间各一段）。
    var segments: [NSRect] = [] {
        didSet { needsDisplay = true }
    }

    init() {
        super.init(frame: .zero)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        // 琥珀色而不是蓝色：选区边框是紫色 (151,107,217)，蓝线会和它糊在一起（0.6.55 实测）。
        NSColor.systemOrange.withAlphaComponent(0.92).setFill()
        for seg in segments where seg.width > 0.5 && seg.height > 0.5 {
            NSBezierPath(roundedRect: seg, xRadius: 1, yRadius: 1).fill()
        }
    }
}
