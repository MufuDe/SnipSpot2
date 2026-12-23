import Cocoa

/// 四点透视校正（从 SnipSpot 1.x 迁过来）：
/// 选区上落四个可以拖的角点，对齐文档四角，回车按单应性变换把梯形拉直，
/// 结果贴回原位置成为新的选区内容，接着还能照常标注/复制/保存。
extension OverlayView {

    // MARK: - 进入 / 退出

    /// 截图区域的像素/点比例
    var quadPixelScale: CGFloat {
        guard let cg = screenshotImage?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              captureDrawRect.width > 1 else { return 2 }
        return CGFloat(cg.width) / captureDrawRect.width
    }

    /// 视图坐标（y 向上）里矩形的四个角：左上、右上、右下、左下
    func quadCorners(of rect: NSRect) -> [NSPoint] {
        [NSPoint(x: rect.minX, y: rect.maxY), NSPoint(x: rect.maxX, y: rect.maxY),
         NSPoint(x: rect.maxX, y: rect.minY), NSPoint(x: rect.minX, y: rect.minY)]
    }

    func enterQuadMode() {
        guard state == .selected, selectionRect.width > 12, selectionRect.height > 12 else {
            showOverlayToast(L("Select an area first"))
            return
        }
        quadMode = true
        quadSelectionBackup = selectionRect
        quadPrepareChrome()
        quadPoints = quadCorners(of: selectionRect.insetBy(dx: 1, dy: 1))
        quadActive = 0
        quadDragIndex = nil
        quadMoveFrom = nil
        quadPreviewDirty = true
        quadOutSize = Perspective.naturalSize(quad: quadPoints, scale: quadPixelScale)
        quadSizeManual = false
        quadLayoutBar()
        createQuadFields()
        renderQuadPreview(force: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func exitQuadMode() {
        removeQuadFields()
        quadMode = false
        quadDragIndex = nil
        quadMoveFrom = nil
        quadPreview = nil
        if let backup = quadSelectionBackup, !backup.isEmpty {
            quadApplySelection(backup)
        }
        quadSelectionBackup = nil
        quadPrepareChrome()
        needsDisplay = true
    }

    // MARK: - 几何

    func quadPathContains(_ p: NSPoint) -> Bool {
        var inside = false
        var j = 3
        for i in 0..<4 {
            let a = quadPoints[i], b = quadPoints[j]
            if (a.y > p.y) != (b.y > p.y),
               p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    func distanceToQuadEdge(_ p: NSPoint) -> CGFloat {
        var best = CGFloat.greatestFiniteMagnitude
        guard quadPoints.count == 4 else { return best }
        for i in 0..<4 {
            let a = quadPoints[i], b = quadPoints[(i + 1) % 4]
            let dx = b.x - a.x, dy = b.y - a.y
            let len2 = dx * dx + dy * dy
            var t: CGFloat = 0
            if len2 > 0.001 { t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2)) }
            let q = NSPoint(x: a.x + dx * t, y: a.y + dy * t)
            best = min(best, hypot(p.x - q.x, p.y - q.y))
        }
        return best
    }

    func quadBoundingRect() -> NSRect {
        let xs = quadPoints.map { $0.x }, ys = quadPoints.map { $0.y }
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        return NSRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    // MARK: - 鼠标

    func quadMouseDown(at p: NSPoint) {
        if quadCancelRect.contains(p) { exitQuadMode(); return }
        if quadResetRect.contains(p) { resetQuadPoints(); return }
        if quadOkRect.contains(p) { commitQuadCorrection(); return }
        if quadBarRect.contains(p) { return }

        // 离哪个角最近就抓哪个（半径 22pt，比画出来的圆大一圈，好抓）
        var best: (Int, CGFloat)?
        for (i, q) in quadPoints.enumerated() {
            let d = hypot(p.x - q.x, p.y - q.y)
            if d <= 22, best == nil || d < best!.1 { best = (i, d) }
        }
        if let b = best {
            quadDragIndex = b.0
            quadActive = b.0
            needsDisplay = true
            return
        }
        if quadPathContains(p) || distanceToQuadEdge(p) <= 10 {
            quadMoveFrom = (p, quadPoints)
            NSCursor.closedHand.set()
        }
    }

    func quadMouseDragged(to p: NSPoint) {
        if let i = quadDragIndex {
            moveQuadPoint(i, to: p)
        } else if let base = quadMoveFrom {
            let dx = p.x - base.mouse.x, dy = p.y - base.mouse.y
            quadPoints = base.points.map {
                NSPoint(x: min(max(0, $0.x + dx), bounds.width),
                        y: min(max(0, $0.y + dy), bounds.height))
            }
            refreshQuadOutputSize()
            quadPreviewDirty = true
            renderQuadPreview(force: false)
            needsDisplay = true
        }
    }

    func quadMouseUp() {
        guard quadDragIndex != nil || quadMoveFrom != nil else { return }
        quadDragIndex = nil
        quadMoveFrom = nil
        renderQuadPreview(force: true)
    }

    func quadCursor(at p: NSPoint) {
        if quadMoveFrom != nil || quadDragIndex != nil { return }
        let near = quadPoints.contains { hypot(p.x - $0.x, p.y - $0.y) <= 22 }
        if near || quadPathContains(p) { NSCursor.openHand.set() } else { NSCursor.crosshair.set() }
    }

    func moveQuadPoint(_ i: Int, to p: NSPoint) {
        guard quadPoints.indices.contains(i) else { return }
        quadPoints[i] = NSPoint(x: min(max(0, p.x), bounds.width),
                                y: min(max(0, p.y), bounds.height))
        refreshQuadOutputSize()
        quadPreviewDirty = true
        renderQuadPreview(force: false)
        needsDisplay = true
    }

    func resetQuadPoints() {
        quadPoints = quadCorners(of: selectionRect.insetBy(dx: 1, dy: 1))
        quadActive = 0
        quadSizeManual = false
        refreshQuadOutputSize()
        quadSyncFields()
        renderQuadPreview(force: true)
        needsDisplay = true
    }

    /// 用户没手动改过输出尺寸时，尺寸跟着四边形走
    func refreshQuadOutputSize() {
        guard !quadSizeManual else { return }
        quadOutSize = Perspective.naturalSize(quad: quadPoints, scale: quadPixelScale)
        quadSyncFields()
    }

    // MARK: - 输出尺寸输入框（手填过就一直按手填的来）

    func quadLayoutBar() {
        let barW: CGFloat = 500, barH: CGFloat = 44
        let x = min(max(16, bounds.midX - barW / 2), max(16, bounds.width - barW - 16))
        let y: CGFloat = 30
        quadBarRect = NSRect(x: x, y: y, width: barW, height: barH)
        quadResetRect = NSRect(x: x + 12, y: y + 7, width: 70, height: 30)
        quadWFieldRect = NSRect(x: quadResetRect.maxX + 12, y: y + 11, width: 66, height: 22)
        quadHFieldRect = NSRect(x: quadWFieldRect.maxX + 20, y: y + 11, width: 66, height: 22)
        quadOkRect = NSRect(x: x + barW - 12 - 92, y: y + 7, width: 92, height: 30)
        quadCancelRect = NSRect(x: quadOkRect.minX - 8 - 64, y: y + 7, width: 64, height: 30)
    }

    func createQuadFields() {
        removeQuadFields()
        quadWField = makeQuadField(value: Int(quadOutSize.width.rounded()))
        quadHField = makeQuadField(value: Int(quadOutSize.height.rounded()))
        if let f = quadWField { f.frame = quadWFieldRect; addSubview(f) }
        if let f = quadHField { f.frame = quadHFieldRect; addSubview(f) }
    }

    func removeQuadFields() {
        quadWField?.removeFromSuperview(); quadWField = nil
        quadHField?.removeFromSuperview(); quadHField = nil
    }

    private func makeQuadField(value: Int) -> NSTextField {
        let f = NSTextField(string: "\(value)")
        f.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        f.textColor = .white
        f.isBordered = false
        f.drawsBackground = true
        f.backgroundColor = NSColor.white.withAlphaComponent(0.16)
        f.focusRingType = .none
        f.alignment = .center
        f.isEditable = true
        f.target = self
        f.action = #selector(quadSizeFieldChanged)
        return f
    }

    func quadSyncFields() {
        quadWField?.stringValue = "\(Int(quadOutSize.width.rounded()))"
        quadHField?.stringValue = "\(Int(quadOutSize.height.rounded()))"
    }

    @objc func quadSizeFieldChanged() {
        let w = max(16, CGFloat(Int(quadWField?.stringValue ?? "") ?? 0))
        let h = max(16, CGFloat(Int(quadHField?.stringValue ?? "") ?? 0))
        quadOutSize = CGSize(width: w, height: h)
        quadSizeManual = true
        quadWField?.stringValue = "\(Int(w))"
        quadHField?.stringValue = "\(Int(h))"
        renderQuadPreview(force: true)
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    // MARK: - 键盘

    /// 返回 true 表示这个键被四点模式吃掉了
    func quadKey(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch event.keyCode {
        case 53: // Esc
            exitQuadMode()
            return true
        case 36, 76: // 回车
            commitQuadCorrection()
            return true
        case 48: // Tab：换角点
            quadActive = (quadActive + 1) % 4
            needsDisplay = true
            return true
        case 123, 124, 125, 126: // ← → ↓ ↑（视图 y 向上，上=+y）
            let step: CGFloat = mods.contains(.shift) ? 10 : 1
            var q = quadPoints[quadActive]
            switch event.keyCode {
            case 123: q.x -= step
            case 124: q.x += step
            case 125: q.y -= step
            default: q.y += step
            }
            moveQuadPoint(quadActive, to: q)
            return true
        default:
            break
        }
        if let ch = event.charactersIgnoringModifiers?.lowercased() {
            if ch == "r" { resetQuadPoints(); return true }
            if let n = Int(ch), n >= 1, n <= 4 {
                quadActive = n - 1
                needsDisplay = true
                return true
            }
        }
        return false
    }

    // MARK: - 出图

    func commitQuadCorrection() {
        guard let screenshot = screenshotImage,
              let cg = screenshot.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let drawRect = captureDrawRect
        let scale = CGFloat(cg.width) / max(1, drawRect.width)
        // 视图坐标（左下原点、y 向上）→ 图片像素坐标（左上原点、y 向下）
        let quadPx = quadPoints.map { p in
            CGPoint(x: (p.x - drawRect.minX) * scale, y: (drawRect.maxY - p.y) * scale)
        }
        let outSize = CGSize(width: max(16, quadOutSize.width.rounded()),
                             height: max(16, quadOutSize.height.rounded()))
        guard let warped = Perspective.warp(cg: cg, quad: quadPx, outSize: outSize) else {
            showOverlayError(L("The four points have no area - adjust a corner and try again"))
            return
        }

        // 校正后的图贴回四边形包围盒的左上角（视图坐标里是 maxY 那条边）
        let box = quadBoundingRect()
        let ptSize = NSSize(width: CGFloat(warped.width) / scale,
                            height: CGFloat(warped.height) / scale)
        var newRect = NSRect(x: box.minX, y: box.maxY - ptSize.height,
                             width: ptSize.width, height: ptSize.height)
        // 别跑出屏幕
        newRect.origin.x = max(0, min(newRect.origin.x, bounds.width - newRect.width))
        newRect.origin.y = max(0, min(newRect.origin.y, bounds.height - newRect.height))
        let warpedImage = NSImage(cgImage: warped, size: ptSize)

        // 合成新底图：原截图 + 把校正结果盖到新选区位置
        let base = screenshot.size
        let composed = NSImage(size: base, flipped: false) { _ in
            screenshot.draw(in: NSRect(origin: .zero, size: base))
            warpedImage.draw(in: newRect)
            return true
        }

        let hadAnnotations = quadClearAnnotations()

        screenshotImage = composed
        removeQuadFields()
        // 校正完最合理的手感是「挪内容」而不是「挪框」，直接切过去
        moveScreenshotMode = true
        quadMode = false
        quadDragIndex = nil
        quadMoveFrom = nil
        quadPreview = nil
        quadSelectionBackup = nil
        quadApplySelection(newRect)
        cachedCompositedImage = nil
        quadPrepareChrome()
        // 模式是刚切过去的，工具条按钮得按新状态重建一次，否则「移动截图」不会亮
        rebuildToolbarLayout()
        repositionToolbars()
        needsDisplay = true
        showOverlayToast(hadAnnotations ? L("Corrected - existing marks were cleared")
                                       : L("Corrected"))
    }

    // MARK: - 预览

    func renderQuadPreview(force: Bool) {
        guard quadMode, let cg = screenshotImage?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            quadPreview = nil
            return
        }
        if !force, Date().timeIntervalSince(quadPreviewAt) < 0.08 { return }
        quadPreviewAt = Date()
        let drawRect = captureDrawRect
        let scale = CGFloat(cg.width) / max(1, drawRect.width)
        let quadPx = quadPoints.map { p in
            CGPoint(x: (p.x - drawRect.minX) * scale, y: (drawRect.maxY - p.y) * scale)
        }
        let boxW: CGFloat = 300, boxH: CGFloat = 210
        let k = min(boxW / max(1, quadOutSize.width), boxH / max(1, quadOutSize.height), 1)
        let pw = max(16, (quadOutSize.width * k).rounded())
        let ph = max(16, (quadOutSize.height * k).rounded())
        guard let out = Perspective.warp(cg: cg, quad: quadPx,
                                        outSize: CGSize(width: pw, height: ph)) else {
            quadPreview = nil
            return
        }
        quadPreview = NSImage(cgImage: out, size: NSSize(width: out.width, height: out.height))
        quadPreviewDirty = false
    }

    // MARK: - 绘制

    func drawQuadMode() {
        guard let ctx = NSGraphicsContext.current else { return }
        ctx.imageInterpolation = .high

        // 原图照画，方便对着下面窗口找边
        screenshotImage?.draw(in: captureDrawRect)

        guard quadPoints.count == 4 else { return }
        let path = NSBezierPath()
        path.move(to: quadPoints[0])
        for q in quadPoints.dropFirst() { path.line(to: q) }
        path.close()
        path.lineJoinStyle = .round

        // 四边形外压暗
        let mask = NSBezierPath(rect: bounds)
        mask.append(path.reversed)
        mask.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.5).setFill()
        mask.fill()

        // 边线：紫色实线 + 白色虚线
        NSColor.systemPurple.setStroke()
        path.lineWidth = 2
        path.stroke()
        path.setLineDash([5, 4], count: 2, phase: 0)
        NSColor.white.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()

        drawQuadPreviewPanel()

        // 四个角点
        for (i, q) in quadPoints.enumerated() {
            let selected = i == quadActive
            let r: CGFloat = selected ? 9 : 7
            let circle = NSBezierPath(ovalIn: NSRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
            (selected ? NSColor.systemPurple : NSColor.white).setFill()
            circle.fill()
            NSColor.black.withAlphaComponent(0.35).setStroke()
            circle.lineWidth = 1
            circle.stroke()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold),
                .foregroundColor: selected ? NSColor.white : NSColor.black,
            ]
            let label = "\(i + 1)" as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: q.x - size.width / 2, y: q.y - size.height / 2),
                       withAttributes: attrs)
        }

        // 拖角点时给个局部放大镜，不然半像素的边很难对齐
        drawQuadLoupe()

        drawQuadBar()
    }

    /// 角点放大镜：4 倍放大角点附近的像素，带十字准星，放在四边形外侧不挡边。
    private func drawQuadLoupe() {
        guard let idx = quadDragIndex, quadPoints.indices.contains(idx),
              let image = screenshotImage else { return }
        let corner = quadPoints[idx]
        let r: CGFloat = 52
        let zoom: CGFloat = 4

        // 沿「角点 → 四边形中心」的反方向摆，尽量不压住正在对的那条边
        let mid = quadPoints.reduce(NSPoint.zero) {
            NSPoint(x: $0.x + $1.x / CGFloat(quadPoints.count),
                    y: $0.y + $1.y / CGFloat(quadPoints.count))
        }
        var dir = NSPoint(x: corner.x - mid.x, y: corner.y - mid.y)
        let len = hypot(dir.x, dir.y)
        if len < 1 { dir = NSPoint(x: 1, y: 1) } else { dir = NSPoint(x: dir.x / len, y: dir.y / len) }
        let margin: CGFloat = 8
        var lc = NSPoint(x: corner.x + dir.x * (r + 26), y: corner.y + dir.y * (r + 26))
        lc.x = min(max(lc.x, r + margin), bounds.width - r - margin)
        lc.y = min(max(lc.y, r + margin), bounds.height - r - margin)
        let lens = NSRect(x: lc.x - r, y: lc.y - r, width: r * 2, height: r * 2)

        // 图像坐标 ← 视图坐标
        let draw = captureDrawRect
        let sx = image.size.width / max(1, draw.width)
        let sy = image.size.height / max(1, draw.height)
        let half = r / zoom
        let src = NSRect(x: (corner.x - draw.minX) * sx - half,
                         y: (corner.y - draw.minY) * sy - half,
                         width: half * 2, height: half * 2)

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: lens).addClip()
        NSColor(white: 0.06, alpha: 1).setFill()
        lens.fill()
        image.draw(in: lens, from: src, operation: .sourceOver, fraction: 1.0)

        // 十字准星（中间留空，方便看清角点本身）
        let gap: CGFloat = 7
        let arm: CGFloat = r * 0.72
        let cross = NSBezierPath()
        cross.lineWidth = 1
        cross.move(to: NSPoint(x: lens.midX - arm, y: lens.midY)); cross.line(to: NSPoint(x: lens.midX - gap, y: lens.midY))
        cross.move(to: NSPoint(x: lens.midX + gap, y: lens.midY)); cross.line(to: NSPoint(x: lens.midX + arm, y: lens.midY))
        cross.move(to: NSPoint(x: lens.midX, y: lens.midY - arm)); cross.line(to: NSPoint(x: lens.midX, y: lens.midY - gap))
        cross.move(to: NSPoint(x: lens.midX, y: lens.midY + gap)); cross.line(to: NSPoint(x: lens.midX, y: lens.midY + arm))
        NSColor.black.withAlphaComponent(0.45).setStroke()
        cross.lineWidth = 3
        cross.stroke()
        NSColor.white.withAlphaComponent(0.9).setStroke()
        cross.lineWidth = 1
        cross.stroke()

        // 角点本身定位成一个小紫方框
        let box: CGFloat = 11
        let dot = NSRect(x: lens.midX - box / 2, y: lens.midY - box / 2, width: box, height: box)
        NSColor.systemPurple.setStroke()
        let dotPath = NSBezierPath(rect: dot)
        dotPath.lineWidth = 1.5
        dotPath.stroke()
        NSGraphicsContext.restoreGraphicsState()

        // 外圈：黑描边保证在浅色背景上也看得清
        let ring = NSBezierPath(ovalIn: lens)
        NSColor.black.withAlphaComponent(0.5).setStroke()
        ring.lineWidth = 4
        ring.stroke()
        NSColor.white.setStroke()
        ring.lineWidth = 1.5
        ring.stroke()
    }

    private func drawQuadPreviewPanel() {
        let panelW: CGFloat = 316, panelH: CGFloat = 226
        let panel = NSRect(x: bounds.maxX - panelW - 24, y: 24, width: panelW, height: panelH)
        quadPreviewRect = panel
        let bg = NSBezierPath(roundedRect: panel, xRadius: 10, yRadius: 10)
        NSColor(white: 0.1, alpha: 0.82).setFill()
        bg.fill()
        if let img = quadPreview {
            let target = panel.insetBy(dx: 8, dy: 28)
            let k = min(target.width / img.size.width, target.height / img.size.height)
            let w = img.size.width * k, h = img.size.height * k
            let r = NSRect(x: target.midX - w / 2, y: target.midY - h / 2 + 6, width: w, height: h)
            NSColor.white.setFill()
            NSBezierPath(rect: r).fill()
            img.draw(in: r)
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.75),
        ]
        let caption = String(format: L("Preview %d x %d"), Int(quadOutSize.width), Int(quadOutSize.height)) as NSString
        let size = caption.size(withAttributes: attrs)
        caption.draw(at: NSPoint(x: panel.midX - size.width / 2, y: panel.minY + 8), withAttributes: attrs)
    }

    private func drawQuadBar() {
        quadLayoutBar()
        let pill = NSBezierPath(roundedRect: quadBarRect, xRadius: quadBarRect.height / 2,
                                yRadius: quadBarRect.height / 2)
        NSColor(white: 0.08, alpha: 0.9).setFill()
        pill.fill()

        drawQuadBarButton(quadResetRect, title: L("Reset"), filled: false)
        drawQuadBarButton(quadCancelRect, title: L("Cancel"), filled: false)
        drawQuadBarButton(quadOkRect, title: L("Correct"), filled: true)

        // 尺寸输入框之间的「×」和单位说明
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.7),
        ]
        let cross = "×" as NSString
        let crossSize = cross.size(withAttributes: attrs)
        cross.draw(at: NSPoint(x: quadWFieldRect.maxX + (quadHFieldRect.minX - quadWFieldRect.maxX - crossSize.width) / 2,
                               y: quadBarRect.midY - crossSize.height / 2),
                   withAttributes: attrs)
        let unit = L("px") as NSString
        let unitAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.5),
        ]
        unit.draw(at: NSPoint(x: quadHFieldRect.maxX + 6, y: quadBarRect.midY - unit.size(withAttributes: unitAttrs).height / 2),
                  withAttributes: unitAttrs)

        // 提示放到栏的上方，别跟按钮叠在一起
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.72),
        ]
        let hint = L("Drag the 4 corners onto the document edges  ·  ⏎ Correct  ·  Esc Cancel") as NSString
        let size = hint.size(withAttributes: hintAttrs)
        let hintRect = NSRect(x: quadBarRect.midX - size.width / 2 - 10,
                              y: quadBarRect.maxY + 9,
                              width: size.width + 20, height: size.height + 10)
        NSColor(white: 0.08, alpha: 0.72).setFill()
        NSBezierPath(roundedRect: hintRect, xRadius: hintRect.height / 2,
                     yRadius: hintRect.height / 2).fill()
        hint.draw(at: NSPoint(x: hintRect.minX + 10, y: hintRect.minY + 5), withAttributes: hintAttrs)
    }

    private func drawQuadBarButton(_ rect: NSRect, title: String, filled: Bool) {
        let p = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        if filled {
            NSColor.systemPurple.setFill()
            p.fill()
        } else {
            NSColor.white.withAlphaComponent(0.14).setFill()
            p.fill()
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let s = title as NSString
        let size = s.size(withAttributes: attrs)
        s.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2),
               withAttributes: attrs)
    }
}
