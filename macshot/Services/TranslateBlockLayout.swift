import Cocoa

/// 译注块的排版：按译文文字量撑宽、撑高，撑高后把下面的块顺延，
/// 免得「英文翻成中文后字多、框还是一行高」把字压到看不见。
enum TranslateBlockLayout {

    static let hPad: CGFloat = 3
    static let vPad: CGFloat = 2

    private static func composed(_ main: String, original: String?, fs: CGFloat, color: NSColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 1
        let s = NSMutableAttributedString(string: main, attributes: [
            .font: NSFont.systemFont(ofSize: fs, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ])
        if let o = original, !o.isEmpty {
            s.append(NSAttributedString(string: "\n" + o, attributes: [
                .font: NSFont.systemFont(ofSize: max(7, fs * 0.6), weight: .regular),
                .foregroundColor: color.withAlphaComponent(0.62),
                .paragraphStyle: paragraph,
            ]))
        }
        return s
    }

    /// 这批块重新排一遍。`maxWidth` 是单块允许的最大宽度（一般是视图宽度）。
    /// 顶边尽量保持原位，只有「撑高后被上一块压到」才往下顺延。
    static func fit(_ anns: [Annotation], maxWidth: CGFloat) {
        let blocks = anns.filter { $0.tool == .translateOverlay }
        guard !blocks.isEmpty else { return }
        // 从上到下（y 向上，maxY 大的在上）
        let ordered = blocks.sorted { $0.boundingRect.maxY > $1.boundingRect.maxY }

        var cursorTop = CGFloat.greatestFiniteMagnitude
        for ann in ordered {
            let rect = ann.boundingRect
            guard rect.width > 2, rect.height > 2 else { continue }
            let parts = (ann.text ?? "").components(separatedBy: TranslationService.originalSeparator)
            let main = parts.first ?? ""
            let original = parts.count > 1 ? parts[1] : nil
            let fs = max(8, ann.fontSize)
            let probe = composed(main, original: original, fs: fs, color: .black)

            // 宽度：按最长一行撑开（下界是原始 OCR 宽度，最多到 maxWidth），字短了也能收回来
            let oneLineW = ceil(probe.size().width) + hPad * 2 + 2
            let baseW = ann.translateBaseWidth > 2 ? ann.translateBaseWidth : rect.width
            let cap = max(maxWidth, baseW)
            let width = min(max(oneLineW, baseW), cap)

            // 高度：按撑开后的宽度重排，需要多高给多高
            let availW = max(10, width - hPad * 2)
            let needed = probe.boundingRect(
                with: NSSize(width: availW, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading]
            ).height + vPad * 2 + 1
            // 下界＝原始 OCR 块的高度（字号就是按它算的），字变短了也能缩回去
            let baseH = ann.fontSize / max(0.1, TranslationService.densityFactor)
            var minH = baseH
            if TranslationService.keepOriginal { minH += baseH * 0.8 }
            let height = max(ceil(needed), minH)

            let top = min(rect.maxY, cursorTop)
            let left = rect.minX
            ann.startPoint = NSPoint(x: left, y: top - height)
            ann.endPoint = NSPoint(x: left + width, y: top)
            cursorTop = top - height - 1
        }
    }
}
