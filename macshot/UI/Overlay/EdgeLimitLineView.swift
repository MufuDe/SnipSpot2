import Cocoa

/// 移动截图顶到屏幕边时，沿选区那条边画的一根细高亮线（2pt）。
/// 用子视图而不是 overlay 的 draw()：overlay 自身绘制在某些窗口层级下不一定可见，
/// 而子视图（工具条、尺寸框、气泡）实测一直可见——0.6.x 里踩过好几次。
/// 不吃鼠标事件，纯提示。
final class EdgeLimitLineView: NSView {

    static let thickness: CGFloat = 4

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        // 用琥珀色：选区边框本身是紫色（151,107,217），蓝色贴边线和它混在一起等于没有。
        layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.92).cgColor
        layer?.cornerRadius = 1
        layer?.masksToBounds = true
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
