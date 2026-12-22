import Cocoa

/// 翻译完成后贴在选区下方的操作条：
/// 按住看原文 / 切换只看原文 / 四种复制方式。
final class TranslateActionBar: NSView {

    enum CopyKind {
        case translation          // 译文，保留 OCR 行
        case translationFlat      // 译文，连排
        case bilingual            // 原文 + 译文
        case bilingualFlat        // 原文 + 译文，连排
    }

    var onHoldOriginal: ((Bool) -> Void)?   // true = 按下，false = 松开
    var onToggleOriginal: (() -> Void)?
    var onCopy: ((CopyKind) -> Void)?
    var onEdit: (() -> Void)?

    private let holdButton = PressHoldButton()
    private let toggleButton = NSButton()
    private let editButton = NSButton()
    private let copyButtons: [(button: NSButton, kind: CopyKind)] = {
        let specs: [(String, CopyKind)] = [
            (L("Copy translation"), .translation),
            (L("Translation, one line"), .translationFlat),
            (L("Copy both"), .bilingual),
            (L("Both, one line"), .bilingualFlat),
        ]
        return specs.map { title, kind in
            let b = NSButton(title: title, target: nil, action: nil)
            return (b, kind)
        }
    }()

    private var separatorViews: [NSView] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.09, alpha: 0.94).cgColor
        layer?.cornerRadius = 9
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor(white: 1, alpha: 0.12).cgColor

        holdButton.title = L("Hold to see original")
        holdButton.onPress = { [weak self] in self?.onHoldOriginal?(true) }
        holdButton.onRelease = { [weak self] in self?.onHoldOriginal?(false) }

        toggleButton.title = L("Show only original")
        toggleButton.target = self
        toggleButton.action = #selector(toggleTapped)

        editButton.title = L("Edit text")
        editButton.target = self
        editButton.action = #selector(editTapped)

        addSubview(holdButton)
        addSubview(toggleButton)
        addSubview(editButton)
        for (b, kind) in copyButtons {
            b.target = self
            b.action = #selector(copyTapped(_:))
            b.tag = tagFor(kind)
            addSubview(b)
        }
        for b in ([holdButton, toggleButton, editButton] + copyButtons.map { $0.button }) {
            style(b)
        }
        // 两组之间的竖线
        for _ in 0..<2 {
            let sep = NSView()
            sep.wantsLayer = true
            sep.layer?.backgroundColor = NSColor(white: 1, alpha: 0.14).cgColor
            addSubview(sep)
            separatorViews.append(sep)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func tagFor(_ kind: CopyKind) -> Int {
        switch kind {
        case .translation: return 0
        case .translationFlat: return 1
        case .bilingual: return 2
        case .bilingualFlat: return 3
        }
    }

    private func kindFor(_ tag: Int) -> CopyKind {
        switch tag {
        case 1: return .translationFlat
        case 2: return .bilingual
        case 3: return .bilingualFlat
        default: return .translation
        }
    }

    private func style(_ button: NSButton) {
        button.isBordered = false
        button.bezelStyle = .inline
        button.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        button.contentTintColor = .white
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92),
        ])
        button.wantsLayer = true
        button.layer?.cornerRadius = 5
    }

    // MARK: - 状态

    /// 切换按钮文案跟着当前显示状态走。
    func updateToggleTitle(showingOriginal: Bool) {
        let title = showingOriginal ? L("Show translation") : L("Show only original")
        toggleButton.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92),
        ])
    }

    // MARK: - 布局

    private var totalWidth: CGFloat = 0

    override func layout() {
        super.layout()
        let h = bounds.height
        let padX: CGFloat = 10
        var x: CGFloat = padX
        func place(_ b: NSView, width: CGFloat) {
            b.frame = NSRect(x: x, y: (h - 20) / 2, width: width, height: 20)
            x += width
        }
        func textWidth(_ b: NSButton) -> CGFloat {
            let w = (b.attributedTitle.string as NSString)
                .size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .medium)]).width
            return ceil(w) + 14
        }

        place(holdButton, width: textWidth(holdButton) + 4)
        x += 6
        place(toggleButton, width: textWidth(toggleButton) + 4)
        x += 6
        place(editButton, width: textWidth(editButton) + 4)
        x += 9
        separatorViews[0].frame = NSRect(x: x, y: 8, width: 1, height: h - 16)
        x += 9
        for (b, _) in copyButtons {
            place(b, width: textWidth(b) + 4)
            x += 4
        }
        x += 5
        separatorViews[1].isHidden = true
        totalWidth = x + padX
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: max(320, preferredWidth()), height: 34)
    }

    /// 按文字量算一遍宽度（不依赖已经布局过，第一次显示就是对的宽度）。
    func preferredWidth() -> CGFloat {
        func textWidth(_ title: String) -> CGFloat {
            ceil((title as NSString).size(
                withAttributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .medium)]).width) + 18
        }
        var w: CGFloat = 10
        w += textWidth(holdButton.attributedTitle.string) + 6
        w += textWidth(toggleButton.attributedTitle.string)
        w += 6 + textWidth(editButton.attributedTitle.string)
        w += 9 + 1 + 9
        for (btn, _) in copyButtons {
            w += textWidth(btn.attributedTitle.string) + 4
        }
        w += 5 + 10
        return w
    }

    @objc private func toggleTapped() { onToggleOriginal?() }

    @objc private func copyTapped(_ sender: NSButton) { onCopy?(kindFor(sender.tag)) }

    @objc private func editTapped() { onEdit?() }
}

/// 按住生效、松开还原的按钮。
final class PressHoldButton: NSButton {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onPress?()
        super.mouseDown(with: event)
        onRelease?()
    }
}
