import Cocoa

/// 操作条上的「改字」：盖在选区上的一小块编辑面板。
/// 不复用画布里的文本编辑器，免得跟 overlay 的坐标/焦点体系打架。
final class TranslateEditSheet: NSView, NSTextViewDelegate {

    var onCommit: ((String) -> Void)?
    var onCancel: (() -> Void)?
    var onRestore: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let originalLabel = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()
    let textView = NSTextView()
    private let cancelButton = NSButton(title: L("Cancel"), target: nil, action: nil)
    private let okButton = NSButton(title: L("Done"), target: nil, action: nil)
    private let restoreButton = NSButton(title: L("Restore"), target: nil, action: nil)
    private var machineTranslation = ""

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
        originalLabel.attributedStringValue = NSAttributedString(string: "", attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.white.withAlphaComponent(0.42),
        ])
        originalLabel.maximumNumberOfLines = 2
        originalLabel.lineBreakMode = .byTruncatingTail
        originalLabel.cell?.wraps = true
        originalLabel.cell?.truncatesLastVisibleLine = true

        textView.isRichText = false
        textView.font = NSFont.systemFont(ofSize: 13)
        textView.textColor = .black
        textView.backgroundColor = NSColor(white: 1, alpha: 0.96)
        textView.textContainerInset = NSSize(width: 5, height: 5)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.allowsUndo = true

        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = NSColor(white: 1, alpha: 0.96)
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 6

        for b in [cancelButton, okButton, restoreButton] { b.bezelStyle = .rounded; b.font = .systemFont(ofSize: 12) }
        restoreButton.target = self
        restoreButton.action = #selector(restoreTapped)
        restoreButton.toolTip = L("Restore machine translation")
        okButton.keyEquivalent = "\r"
        okButton.target = self
        okButton.action = #selector(okTapped)
        okButton.contentTintColor = .white
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)

        textView.delegate = self

        for v in [titleLabel, originalLabel, scroll, restoreButton, cancelButton, okButton] as [NSView] { addSubview(v) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(original: String, translation: String, machineTranslation: String) {
        self.machineTranslation = machineTranslation
        // 已经是机器译文时没什么可复原的
        restoreButton.isEnabled = !machineTranslation.isEmpty && translation != machineTranslation
        originalLabel.stringValue = original.isEmpty ? "" : L("Original: ") + original
        originalLabel.isHidden = original.isEmpty
        textView.string = translation
    }

    var preferredSize: NSSize { NSSize(width: 440, height: 172) }

    override func layout() {
        super.layout()
        let w = bounds.width
        titleLabel.frame = NSRect(x: 14, y: bounds.height - 26, width: w - 28, height: 16)
        originalLabel.frame = NSRect(x: 14, y: bounds.height - 68, width: w - 28, height: 38)
        let scrollTop: CGFloat = originalLabel.isHidden ? bounds.height - 34 : bounds.height - 74
        scroll.frame = NSRect(x: 14, y: 44, width: w - 28, height: max(40, scrollTop - 44))
        restoreButton.frame = NSRect(x: 14, y: 12, width: 76, height: 24)
        okButton.frame = NSRect(x: w - 14 - 62, y: 12, width: 62, height: 24)
        cancelButton.frame = NSRect(x: w - 14 - 62 - 8 - 62, y: 12, width: 62, height: 24)
    }

    func focus() {
        window?.makeFirstResponder(textView)
    }

    @objc private func okTapped() { onCommit?(textView.string) }

    /// 复原：把机器译文放回编辑框（顺手提交，等于一键反悔）
    @objc private func restoreTapped() {
        textView.string = machineTranslation
        onRestore?()
    }

    // Esc 放弃修改、Cmd+Return 直接提交（Return 本身留给换行）
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            onCancel?()
            return true
        }
        if selector == #selector(NSResponder.insertNewline(_:)),
           NSApp.currentEvent?.modifierFlags.contains(.command) == true {
            onCommit?(textView.string)
            return true
        }
        return false
    }

    @objc private func cancelTapped() { onCancel?() }
}
