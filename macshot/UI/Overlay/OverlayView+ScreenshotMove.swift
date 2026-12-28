import Cocoa

/// 移动截图：框和框里的画面当成一整块搬走。
/// 跟「移动选区」的区别 —— 移动选区是框在冻结画面上滑，内容会换；
/// 这里是内容跟着框一起走，看到的还是原来那几张图。
/// 做法：底图整体按位移重画（框外的部分用原画面兜住，不留透明），
/// 同时把 selectionRect 平移同样的距离，于是框和内容严丝合缝地一起动。
extension OverlayView {

    func toggleMoveScreenshotMode() {
        guard !quadMode else { return }
        // 两个「移动」是互斥的：从移动选区切过来时先把那边收掉，不然光标和按钮状态会打架
        if isKeyboardMoveSelectionActive { endKeyboardMoveSelection() }
        moveScreenshotMode.toggle()
        resetScreenshotNudgeSession()
        if !moveScreenshotMode { hideMoveLimitLines() }
        rebuildToolbarLayout()
        repositionToolbars()
        needsDisplay = true
        showSelectionBubble(moveScreenshotMode ? L("Move Screenshot: drag to move frame and image")
                                               : L("Move Screenshot: off"))
    }

    func beginScreenshotMove(at p: NSPoint) {
        guard state == .selected, let image = screenshotImage else { return }
        screenshotMoveStartImage = image
        screenshotMoveStartRect = selectionRect
        screenshotMoveStartPoint = p
        screenshotMoveTick = .distantPast
        screenshotMoveAppliedDx = 0
        screenshotMoveAppliedDy = 0
        // 记下拖动前的样子，松手后整块入撤销栈（画面搬走了必须能撤回来）
        resetScreenshotNudgeSession()
        screenshotMoveStartAnnotations = annotations.map { ($0, $0.clone()) }
        screenshotMoveWasShifted = screenshotShifted
        NSCursor.closedHand.set()
    }

    func updateScreenshotMove(to p: NSPoint, force: Bool = false, modifiers: NSEvent.ModifierFlags? = nil) {
        guard let start = screenshotMoveStartImage,
              let origin = screenshotMoveStartPoint else { return }
        let now = Date()
        // ~30fps，别把主线程拖死；松手时 force 收尾，别停在最后一帧之前
        if !force, now.timeIntervalSince(screenshotMoveTick) < 0.033 { return }
        screenshotMoveTick = now

        var dx = (p.x - origin.x).rounded()
        var dy = (p.y - origin.y).rounded()
        // 按住 ⇧ 锁轴：只走位移大的那个方向，方便把面板贴着某条边对齐
        if (modifiers ?? NSEvent.modifierFlags).contains(.shift), dx != 0 || dy != 0 {
            if abs(dx) >= abs(dy) { dy = 0 } else { dx = 0 }
        }
        // 别让整块跑出屏幕
        let base = screenshotMoveStartRect
        dx = max(-base.minX, min(dx, bounds.width - base.maxX))
        dy = max(-base.minY, min(dy, bounds.height - base.maxY))
        // 拖回起点时 dx/dy 会归零，此时要把标注也退回去，不能直接 return
        if dx == 0, dy == 0, screenshotMoveAppliedDx == 0, screenshotMoveAppliedDy == 0 { return }

        // 贴到屏边就吸附齐平（鼠标指针到边只能到 981.x，否则永远差 1–2pt）
        selectionRect = edgeSnappedSelection(base.offsetBy(dx: dx, dy: dy))
        stampFrame(base: start, src: screenshotMoveStartRect, dx: dx, dy: dy)
        // 标注跟着框一起走：按「相对上一次」的增量平移，避免累积漂移
        let stepX = dx - screenshotMoveAppliedDx
        let stepY = dy - screenshotMoveAppliedDy
        if stepX != 0 || stepY != 0 {
            for ann in annotations {
                ann.move(dx: stepX, dy: stepY)
                if ann.tool == .loupe, let src = ann.loupeSourceRect {
                    ann.loupeSourceRect = src.offsetBy(dx: stepX, dy: stepY)
                }
            }
            screenshotMoveAppliedDx = dx
            screenshotMoveAppliedDy = dy
            cachedCompositedImage = nil
        }
        updateResolutionBox()   // 尺寸气泡（800 × 480）跟着整块一起走
        repositionToolbars()
        refreshMoveLimitLinesForCurrentRect()
    }

    /// 统一入口：只看「现在这条边是不是贴着屏幕边」，而不是看这一帧推了多少。
    /// 为什么不用位移判断：「推过头才算贴边」在手指停在屏边不动、或拖动是分帧增量时，
    /// 这一帧的 delta 可能正好是 0/刚好够，线就闪掉不亮 —— 实测踩到底边亮、右边缘灭。
    /// 改成看结果：只要那条边和屏幕边齐平（容差 0.5pt）就亮，稳、也不会有符号搞反的问题。
    func refreshMoveLimitLinesForCurrentRect() {
        // 3pt 而不是 0.5pt：夹取后的选区并不总是精确等于屏幕 bounds（实测底边差 2.5pt），
        // 手柄那圈边框本身也有厚度，3pt 以内肉眼看就是贴住了。
        let tol: CGFloat = 3
        guard !selectionRect.isEmpty else {
            hideMoveLimitLines()
            return
        }
        updateMoveLimitLines(
            hitLeft: selectionRect.minX <= tol,
            hitRight: selectionRect.maxX >= bounds.width - tol,
            hitBottom: selectionRect.minY <= tol,
            hitTop: selectionRect.maxY >= bounds.height - tol)
    }

    /// 显示 / 收起贴边高亮线。四条边各一根，跟着选区那条边摆。
    /// 用子视图而不是 draw()：overlay 自身绘制在某些窗口层级下不一定可见。
    func updateMoveLimitLines(hitLeft: Bool, hitRight: Bool, hitBottom: Bool, hitTop: Bool) {
        let hits = [hitLeft, hitRight, hitBottom, hitTop]
        if moveLimitLines.isEmpty {
            moveLimitLines = (0..<4).map { _ in
                let line = EdgeLimitLineView()
                addSubview(line)
                return line
            }
        }
        guard !selectionRect.isEmpty else {
            for line in moveLimitLines { line.isHidden = true }
            return
        }
        let r = selectionRect
        // 往里缩 2pt 画：贴着边框外面画会和选区边框重叠，看起来像边框变了个颜色。
        // 沿边方向按段画，绕开三个手柄（两角 + 中点），每侧各留 handleHalf 的空隙。
        let inset: CGFloat = 2
        let handleHalf = handleSize / 2 + 3
        let t = EdgeLimitLineView.thickness

        func spans(length: CGFloat) -> [CGFloat] {
            guard length > 0 else { return [] }
            let a = (handleHalf, length / 2 - handleHalf)
            let b = (length / 2 + handleHalf, length - handleHalf)
            return [a, b].filter { $0.1 - $0.0 > 1 }.flatMap { [$0.0, $0.1] }
        }

        let vertical = spans(length: r.height)
        let horizontal = spans(length: r.width)
        // 每根边：strip 矩形 + 本地的两段
        let strips: [NSRect] = [
            NSRect(x: r.minX + inset, y: r.minY, width: t, height: r.height),          // 左
            NSRect(x: r.maxX - inset - t, y: r.minY, width: t, height: r.height),      // 右
            NSRect(x: r.minX, y: r.minY + inset, width: r.width, height: t),           // 下
            NSRect(x: r.minX, y: r.maxY - inset - t, width: r.width, height: t),       // 上
        ]
        var localSegs: [[NSRect]] = [[], [], [], []]
        for k in stride(from: 0, to: vertical.count, by: 2) {
            let y0 = vertical[k], y1 = vertical[k + 1]
            localSegs[0].append(NSRect(x: 0, y: y0, width: t, height: y1 - y0))
            localSegs[1].append(NSRect(x: 0, y: y0, width: t, height: y1 - y0))
        }
        for k in stride(from: 0, to: horizontal.count, by: 2) {
            let x0 = horizontal[k], x1 = horizontal[k + 1]
            localSegs[2].append(NSRect(x: x0, y: 0, width: x1 - x0, height: t))
            localSegs[3].append(NSRect(x: x0, y: 0, width: x1 - x0, height: t))
        }

        for (i, hit) in hits.enumerated() {
            let line = moveLimitLines[i]
            line.isHidden = !hit
            if hit {
                line.frame = strips[i]
                line.segments = localSegs[i]
            }
        }
        // 状态式判定下这里每帧都会命中，气泡只说一次（离开边缘后再贴上才会再说）
        if hits.contains(true) {
            if !moveLimitToastNotified {
                moveLimitToastNotified = true
                showEdgeLimitToast()
            }
        } else {
            moveLimitToastNotified = false
        }
    }

    func hideMoveLimitLines() {
        moveLimitHideTask?.cancel()
        moveLimitHideTask = nil
        moveLimitToastNotified = false
        for line in moveLimitLines { line.isHidden = true }
    }

    func endScreenshotMove() {
        hideMoveLimitLines()
        // 真的挪了才记一步撤销；只是点一下没动就不该占一格
        if let base = screenshotMoveStartImage, selectionRect != screenshotMoveStartRect {
            undoStack.append(.screenshotMove(previousImage: base,
                                            previousSelectionRect: screenshotMoveStartRect,
                                            annotationSnapshots: screenshotMoveStartAnnotations,
                                            wasShifted: screenshotMoveWasShifted))
            redoStack.removeAll()
        }
        screenshotMoveStartAnnotations = []
        screenshotMoveAppliedDx = 0
        screenshotMoveAppliedDy = 0
        screenshotMoveStartImage = nil
        screenshotMoveStartRect = .zero
        screenshotMoveStartPoint = nil
        NSCursor.openHand.set()
        needsDisplay = true
    }

    /// 方向键微调整块（1pt，按住 ⇧ 10pt）。
    /// 连续按一小段时间算一次撤销，不会每按一下占一格。
    @discardableResult
    func nudgeScreenshot(dx: CGFloat, dy: CGFloat) -> Bool {
        guard state == .selected, let current = screenshotImage else { return false }
        let now = Date()
        let freshSession = screenshotNudgeBaseImage == nil
            || now.timeIntervalSince(lastScreenshotNudgeAt) > 1.5
        if freshSession {
            screenshotNudgeBaseImage = current
            screenshotNudgeBaseRect = selectionRect
            screenshotNudgeOffset = .zero
            undoStack.append(.screenshotMove(
                previousImage: (current.copy() as? NSImage) ?? current,
                previousSelectionRect: selectionRect,
                annotationSnapshots: annotations.map { ($0, $0.clone()) },
                wasShifted: screenshotShifted))
            redoStack.removeAll()
        }
        lastScreenshotNudgeAt = now
        guard let base = screenshotNudgeBaseImage else { return false }

        let baseRect = screenshotNudgeBaseRect
        var nx = screenshotNudgeOffset.x + dx
        var ny = screenshotNudgeOffset.y + dy
        nx = max(-baseRect.minX, min(nx, bounds.width - baseRect.maxX))
        ny = max(-baseRect.minY, min(ny, bounds.height - baseRect.maxY))
        let realDx = nx - screenshotNudgeOffset.x
        let realDy = ny - screenshotNudgeOffset.y
        if realDx == 0, realDy == 0 {
            // 已经贴边：这次不动画面，但「顶住了」这件事必须让人看见 —— 亮线就走这里。
            refreshMoveLimitLinesForCurrentRect()
            if moveLimitLines.contains(where: { !$0.isHidden }) { scheduleMoveLimitAutoHide() }
            return false
        }

        screenshotNudgeOffset = NSPoint(x: nx, y: ny)
        selectionRect = edgeSnappedSelection(baseRect.offsetBy(dx: nx, dy: ny))
        stampFrame(base: base, src: baseRect, dx: nx, dy: ny)
        for ann in annotations {
            ann.move(dx: realDx, dy: realDy)
            if ann.tool == .loupe, let src = ann.loupeSourceRect {
                ann.loupeSourceRect = src.offsetBy(dx: realDx, dy: realDy)
            }
        }
        cachedCompositedImage = nil
        updateResolutionBox()
        repositionToolbars()
        // 和拖动同一套反馈：顶到屏幕边就亮线，松键 0.4 秒后自己收掉。
        refreshMoveLimitLinesForCurrentRect()
        if moveLimitLines.contains(where: { !$0.isHidden }) {
            scheduleMoveLimitAutoHide()
        }
        needsDisplay = true
        return true
    }

    /// 方向键是「按一下走一步」，不像拖动有松手这个动作，
    /// 所以贴边线要自己退场：0.4 秒没再顶边就收掉。
    func scheduleMoveLimitAutoHide(after delay: Double = 0.4) {
        moveLimitHideTask?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.hideMoveLimitLines() }
        moveLimitHideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }

    /// 结束微调会话（换模式、开始拖动、撤销重做时都要断开基准）
    func resetScreenshotNudgeSession() {
        screenshotNudgeBaseImage = nil
        screenshotNudgeBaseRect = .zero
        screenshotNudgeOffset = .zero
        lastScreenshotNudgeAt = .distantPast
    }

    /// 以拖拽起点的底图为基准重新合成（不累积重采样，画质不会越拖越糊）。
    /// 底图原样铺满，只把「原框里那块内容」贴到框的新位置 ——
    /// 于是整块（框+画面）在一起挪，框外的背景完全不动。
    private func stampFrame(base: NSImage, src: NSRect, dx: CGFloat, dy: CGFloat) {
        let size = base.size
        let dest = src.offsetBy(dx: dx, dy: dy)
        let out = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect, from: .zero, operation: .copy, fraction: 1.0)
            base.draw(in: dest, from: src, operation: .copy, fraction: 1.0)
            return true
        }
        screenshotImage = out
        if !screenshotShifted {
            screenshotShifted = true
            rebuildToolbarLayout()   // 「移动选区」这时候就该变灰
            repositionToolbars()
        }
        cachedCompositedImage = nil
        needsDisplay = true
    }
}
