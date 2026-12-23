import Cocoa

/// 操作条上的「改字」：盖在选区上的一小块编辑面板。
/// 不复用画布里的文本编辑器，免得跟 overlay 的坐标/焦点体系打架。
/// 支持多块；每块一行「原文（只读小字） + 多行可编辑译文」。
final class TranslateEditSheet: NSView, NSTextViewDelegate {

    struct Row {
        let original: String
        var translation: String
        var machine: String
    }

    var onCommit: (([String]) -> Void)?
    var onCancel: (() -> Void)?
    var onRestore: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let restoreButton = NSButton(title: L("Restore"), target: nil, action: nil)
    private let cancelButton = NSButton(title: L("Cancel"), target: nil, action: nil)
    private let okButton = NSButton(title: L("Done"), target: nil, action: nil)

    private struct RowView {
        let label: NSTextField
        let scroll: NSScrollView
        let textView: NSTextView
        var fieldH: CGFloat
    }
    private var rowViews: [RowView] = []
    private var rows: [Row] = []

    private let rowLabelH: CGFloat = 14
    private let rowGap: CGFloat = 8
    private let padX: CGFloat = 14
    private let width: CGFloat = 460

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.11, alpha: 0.97).cgColor
        layer?.cornerRadius = 10
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -3)

        titleLabel.attributedStringValue = NSAttributedString(string: L("Edit translation"), attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.55),
        ])

        for b in [cancelButton, okButton, restoreButton] {
            b.bezelStyle = .rounded
            b.font = .systemFont(ofSize: 12)
        }
        okButton.target = self
        okButton.action = #selector(okTapped)
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)
        restoreButton.target = self
        restoreButton.action = #selector(restoreTapped)
        restoreButton.toolTip = L("Restore machine translation")

        for v in [titleLabel, restoreButton, cancelButton, okButton] as [NSView] { addSubview(v) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - 数据

    private func makeRowView() -> RowView {
        let label = NSTextField(labelWithString: "")
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingTail

        let tv = NSTextView()
        tv.isRichText = false
        tv.font = NSFont.systemFont(ofSize: 12.5)
        tv.textColor = .black
        tv.backgroundColor = NSColor(white: 1, alpha: 0.97)
        tv.textContainerInset = NSSize(width: 4, height: 4)
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.allowsUndo = true
        tv.delegate = self

        let scroll = NSScrollView()
        scroll.documentView = tv
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = NSColor(white: 1, alpha: 0.97)
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 4

        addSubview(label)
        addSubview(scroll)
        return RowView(label: label, scroll: scroll, textView: tv, fieldH: 44)
    }

    /// 按文字量算每块编辑框的高度（2 行起，封顶 6 行左右）
    private func fieldHeight(for text: String) -> CGFloat {
        let availW = width - padX * 2 - 12
        let attr = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12.5),
        ])
        let h = attr.boundingRect(with: NSSize(width: availW, height: .greatestFiniteMagnitude),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        return min(max(44, ceil(h) + 12), 132)
    }

    func configure(rows: [Row]) {
        while rowViews.count > rows.count {
            let r = rowViews.removeLast()
            r.label.removeFromSuperview()
            r.scroll.removeFromSuperview()
        }
        while rowViews.count < rows.count {
            rowViews.append(makeRowView())
        }
        self.rows = rows
        for (i, row) in rows.enumerated() {
            var rv = rowViews[i]
            rv.fieldH = fieldHeight(for: row.translation)
            rv.label.attributedStringValue = NSAttributedString(
                string: L("Original: ") + row.original,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 10.5),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.42),
                ])
            rv.label.isHidden = row.original.isEmpty
            rv.textView.string = row.translation
            rowViews[i] = rv
        }
        let canRestore = rows.contains { !$0.machine.isEmpty && $0.translation != $0.machine }
        restoreButton.isEnabled = canRestore
    }

    var preferredSize: NSSize {
        let body = rowViews.reduce(CGFloat(0)) { $0 + rowLabelH + $1.fieldH + rowGap }
        return NSSize(width: width, height: 34 + max(body, 60) + 40)
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        titleLabel.frame = NSRect(x: padX, y: bounds.height - 24, width: w - padX * 2, height: 15)
        var y = bounds.height - 24 - rowLabelH - 6
        for rv in rowViews {
            y -= rv.fieldH
            rv.scroll.frame = NSRect(x: padX, y: y, width: w - padX * 2, height: rv.fieldH)
            rv.label.frame = NSRect(x: padX, y: y + rv.fieldH + 3, width: w - padX * 2, height: rowLabelH)
            y -= (rowLabelH + rowGap)
        }
        restoreButton.frame = NSRect(x: padX, y: 12, width: 76, height: 24)
        okButton.frame = NSRect(x: w - padX - 62, y: 12, width: 62, height: 24)
        cancelButton.frame = NSRect(x: w - padX - 62 - 8 - 62, y: 12, width: 62, height: 24)
    }

    func focus() {
        guard let first = rowViews.first else { return }
        window?.makeFirstResponder(first.textView)
        first.textView.selectAll(nil)
    }

    private var currentTexts: [String] { rowViews.map { $0.textView.string } }

    // MARK: - 动作

    @objc private func okTapped() { onCommit?(currentTexts) }
    @objc private func cancelTapped() { onCancel?() }

    /// 复原：把每行换回机器译文并直接写回画布
    @objc private func restoreTapped() {
        for (i, row) in rows.enumerated() where i < rowViews.count {
            rowViews[i].textView.string = row.machine
        }
        onRestore?()
    }

    /// Esc 放弃修改、⌘↩ 提交（回车留给换行）
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            onCancel?()
            return true
        }
        if selector == #selector(NSResponder.insertNewline(_:)),
           NSApp.currentEvent?.modifierFlags.contains(.command) == true {
            onCommit?(currentTexts)
            return true
        }
        return false
    }
}
