import Cocoa

/// 移动截图：选区框不动，只把冻结帧里的画面内容挪一挪。
/// 跟「移动选区」互补 —— 前者挑内容，后者挪框。
/// 实现上是把内容按位移重新合成为一张新底图（只换选区内部），
/// 这样绘制、导出、OCR/翻译取图全都沿用原路径，不用到处加偏移。
extension OverlayView {

    func toggleMoveScreenshotMode() {
        guard !quadMode else { return }
        moveScreenshotMode.toggle()
        rebuildToolbarLayout()
        repositionToolbars()
        needsDisplay = true
        showOverlayToast(moveScreenshotMode ? L("Move Screenshot: drag inside the frame")
                                            : L("Move Screenshot: off"))
    }

    func beginScreenshotMove(at p: NSPoint) {
        guard state == .selected, let image = screenshotImage else { return }
        screenshotMoveStartImage = image
        screenshotMoveStartPoint = p
        screenshotMoveTick = .distantPast
        NSCursor.closedHand.set()
    }

    func updateScreenshotMove(to p: NSPoint) {
        guard let start = screenshotMoveStartImage, let origin = screenshotMoveStartPoint else { return }
        let now = Date()
        if now.timeIntervalSince(screenshotMoveTick) < 0.033 { return }   // ~30fps，别把主线程拖死
        screenshotMoveTick = now
        let dx = (p.x - origin.x).rounded()
        let dy = (p.y - origin.y).rounded()
        guard dx != 0 || dy != 0 else { return }
        applyScreenshotShift(base: start, dx: dx, dy: dy)
    }

    func endScreenshotMove() {
        screenshotMoveStartImage = nil
        screenshotMoveStartPoint = nil
        NSCursor.openHand.set()
        needsDisplay = true
    }

    /// 以拖拽起点的底图为基准重新合成（不累积重采样，画质不会越拖越糊）
    private func applyScreenshotShift(base: NSImage, dx: CGFloat, dy: CGFloat) {
        let size = base.size
        let clip = selectionRect
        let shifted = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect, from: .zero, operation: .copy, fraction: 1.0)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: clip).setClip()
            base.draw(in: NSRect(x: dx, y: dy, width: size.width, height: size.height),
                      from: .zero, operation: .copy, fraction: 1.0)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        screenshotImage = shifted
        cachedCompositedImage = nil
        needsDisplay = true
    }
}
