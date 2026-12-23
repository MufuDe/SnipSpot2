import Cocoa

/// 译文块的单块右键菜单：只对着一块操作，不用整批来。
extension OverlayView {

    /// 鼠标点（视图坐标）落在哪一块译文上
    func translateBlock(at point: NSPoint) -> Annotation? {
        let canvasPoint = viewToCanvas(point)
        // Annotation.hitTest 对 .translateOverlay 没有分支（落到 default 返回 false），
        // 这里直接按块矩形判断。
        return annotations.reversed().first {
            $0.tool == .translateOverlay && $0.boundingRect.insetBy(dx: -1, dy: -1).contains(canvasPoint)
        }
    }

    func showTranslateBlockContextMenu(for ann: Annotation, event: NSEvent) {
        translateMenuBlock = ann
        let menu = NSMenu()
        menu.autoenablesItems = false
        let entries: [(String, Selector)] = [
            (L("Copy This Block"), #selector(copyTranslateBlockTranslation(_:))),
            (L("Copy This Block Original"), #selector(copyTranslateBlockOriginal(_:))),
            (L("Retranslate This Block"), #selector(retranslateTranslateBlock(_:))),
        ]
        for (title, sel) in entries {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
        translateMenuBlock = nil
    }

    private func blockParts(_ ann: Annotation) -> (translated: String, original: String) {
        let parts = (ann.text ?? "").components(separatedBy: TranslationService.originalSeparator)
        return (parts.first ?? "", parts.count > 1 ? parts[1] : "")
    }

    @objc func copyTranslateBlockTranslation(_ sender: Any?) {
        guard let ann = translateMenuBlock else { return }
        copyToPasteboard(blockParts(ann).translated)
    }

    @objc func copyTranslateBlockOriginal(_ sender: Any?) {
        guard let ann = translateMenuBlock else { return }
        copyToPasteboard(blockParts(ann).original)
    }

    /// 只重翻这一块：拿它的原文再走一次翻译，其它块不动
    @objc func retranslateTranslateBlock(_ sender: Any?) {
        guard let ann = translateMenuBlock else { return }
        let original = blockParts(ann).original
        guard !original.isEmpty else { return }
        showOverlayToast(L("Translating..."))

        let finish: (Result<[String], Error>) -> Void = { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let error):
                self.showOverlayError("Translation failed: \(error.localizedDescription)")
            case .success(let texts):
                guard let text = texts.first?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !text.isEmpty else { return }
                ann.text = text + TranslationService.originalSeparator + original
                self.translateMachineText[ObjectIdentifier(ann)] = text
                // 字数变了就重排：这块撑开、下面的块顺延，选框跟着重算
                TranslateBlockLayout.fit(self.annotations + self.translateStash,
                                         maxWidth: self.bounds.width - 12)
                self.expandSelectionToFitTranslateBlocks()
                self.cachedCompositedImage = nil
                self.showOverlayToast(L("Retranslated"))
                self.needsDisplay = true
            }
        }
        if TranslationService.autoDirection {
            TranslationService.translateBatchAuto(texts: [original], completion: finish)
        } else {
            TranslationService.translateBatch(texts: [original],
                                             targetLang: TranslationService.targetLanguage,
                                             completion: finish)
        }
    }
}
