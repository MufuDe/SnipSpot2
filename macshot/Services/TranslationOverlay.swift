import Cocoa
import Vision

/// Handles text translation overlay: OCR → translate → create overlay annotations.
enum TranslateOverlay {

    /// Perform OCR + translation on the selected region. Calls completion with overlay annotations.
    static func translate(
        screenshot: NSImage,
        selectionRect: NSRect,
        captureDrawRect: NSRect,
        targetLang: String,
        onError: @escaping (String) -> Void,
        completion: @escaping ([Annotation]) -> Void
    ) {
        let regionImage = NSImage(size: selectionRect.size, flipped: false) { _ in
            screenshot.draw(in: NSRect(x: -selectionRect.origin.x, y: -selectionRect.origin.y,
                                       width: captureDrawRect.width, height: captureDrawRect.height),
                            from: .zero, operation: .copy, fraction: 1.0)
            return true
        }

        guard let tiffData = regionImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let cgImage = bitmap.cgImage else {
            onError("Failed to process image")
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            VisionOCR.performTextRecognition(cgImage: cgImage) { observations, error in
                if let error = error {
                    DispatchQueue.main.async { onError("OCR failed: \(error.localizedDescription)") }
                    return
                }

                guard !observations.isEmpty else {
                    DispatchQueue.main.async { onError("No text found in selection.") }
                    return
                }

                let lines = observations.compactMap { obs -> (text: String, box: CGRect)? in
                    let t = obs.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return nil }
                    return (t, obs.boundingBox)
                }
                // 逐行替换会让框越换越小（英文换中文后字多、框还是原来那一行高），
                // 所以先把相邻行并成段落再翻：框变高，字号自然跟着变大。
                let blocks = mergeIntoParagraphs(lines)

                let finish: (Result<[String], Error>) -> Void = { result in
                    switch result {
                    case .failure(let error):
                        DispatchQueue.main.async { onError("Translation failed: \(error.localizedDescription)") }
                    case .success(let translations):
                        var annotations: [Annotation] = []
                        let groupID = UUID()
                        let density = TranslationService.densityFactor
                        let keepOriginal = TranslationService.keepOriginal

                        for (i, block) in blocks.enumerated() {
                            guard i < translations.count else { continue }
                            let translated = translations[i].trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !translated.isEmpty else { continue }

                            let box = block.box
                            let padding: CGFloat = 1
                            let viewX = selectionRect.origin.x + box.origin.x * selectionRect.width - padding
                            let viewY = selectionRect.origin.y + box.origin.y * selectionRect.height - padding
                            let viewW = box.width * selectionRect.width + padding * 2
                            var viewH = box.height * selectionRect.height + padding * 2
                            // 保留原文时把块往下撑一段（顶边不动、底边下沉），
                            // 用来看下那行小字原文；字号仍按原始块高算，不会变小
                            var startY = viewY
                            var drawH = viewH
                            if keepOriginal {
                                let extra = viewH * 0.8
                                startY -= extra
                                drawH += extra
                            }

                            let bgColor = sampleAverageColor(in: cgImage, region: CGRect(
                                x: box.origin.x * CGFloat(cgImage.width),
                                y: box.origin.y * CGFloat(cgImage.height),
                                width: box.width * CGFloat(cgImage.width),
                                height: box.height * CGFloat(cgImage.height)
                            ))

                            let ann = Annotation(
                                tool: .translateOverlay,
                                startPoint: NSPoint(x: viewX, y: startY),
                                endPoint: NSPoint(x: viewX + viewW, y: startY + drawH),
                                color: bgColor, strokeWidth: 0
                            )
                            // 译文和原文始终都存下来：渲染只看设置，复制/对照随时可以用
                            ann.text = translated + TranslationService.originalSeparator + block.text
                            ann.translateBaseWidth = viewW
                            ann.fontSize = max(7, viewH * density)
                            ann.groupID = groupID
                            annotations.append(ann)
                        }

                        DispatchQueue.main.async { completion(annotations) }
                    }
                }

                let texts = blocks.map { $0.text }
                if TranslationService.autoDirection {
                    // 自动判断：中文块翻英文，其它语言的块翻中文
                    TranslationService.translateBatchAuto(texts: texts, completion: finish)
                } else {
                    TranslationService.translateBatch(texts: texts, targetLang: targetLang, completion: finish)
                }
            }
        }
    }

    // MARK: - 段落合并

    /// 把 OCR 的逐行结果按「同一段」的规则并起来：垂直间距小、左边界接近就算同一段。
    /// Vision 的 boundingBox 是左下原点、y 向上的归一化坐标。
    private static func mergeIntoParagraphs(
        _ lines: [(text: String, box: CGRect)]
    ) -> [(text: String, box: CGRect)] {
        guard lines.count > 1 else { return lines }

        // 从上到下、从左到右
        let sorted = lines.sorted {
            if abs($0.box.midY - $1.box.midY) > $0.box.height * 0.5 {
                return $0.box.midY > $1.box.midY
            }
            return $0.box.minX < $1.box.minX
        }

        var out: [(text: String, box: CGRect)] = []
        var curText: [String] = []
        var curBox: CGRect?
        var curLang: String?

        func flush() {
            guard let b = curBox, !curText.isEmpty else { return }
            out.append((curText.joined(separator: "\n"), b))
            curText = []
            curBox = nil
            curLang = nil
        }

        for line in sorted {
            let lang = TranslationService.detectedLanguage(of: line.text)
                .map { String($0.prefix(2)) }
            guard let b = curBox else {
                curText = [line.text]
                curBox = line.box
                curLang = lang
                continue
            }
            // 不同语言的行不合并：一段只能有一种目标语言，中英混排并在一起会翻乱
            let sameLang = (lang == nil || curLang == nil || lang == curLang)
            let gap = b.minY - line.box.maxY            // 行间距（y 向上）
            let lineH = max(1, min(b.height, line.box.height))
            let leftClose = abs(line.box.minX - b.minX) < lineH * 1.2
            let noOverlap = line.box.maxY <= b.maxY + lineH * 0.3
            if sameLang, gap >= -lineH * 0.3, gap < lineH * 0.85, leftClose, noOverlap {
                curText.append(line.text)
                curBox = b.union(line.box)
                if curLang == nil { curLang = lang }
            } else {
                flush()
                curText = [line.text]
                curBox = line.box
                curLang = lang
            }
        }
        flush()
        return out
    }

    // MARK: - Helpers

    private static func sampleAverageColor(in cgImage: CGImage, region: CGRect) -> NSColor {
        let clampedX = max(0, min(Int(region.origin.x), cgImage.width - 1))
        let clampedY = max(0, min(Int(region.origin.y), cgImage.height - 1))
        let clampedW = min(max(1, Int(region.width)), cgImage.width - clampedX)
        let clampedH = min(max(1, Int(region.height)), cgImage.height - clampedY)
        guard clampedW > 0, clampedH > 0 else { return .white }

        let thumbW = 4, thumbH = 4
        var pixelData = [UInt8](repeating: 0, count: thumbW * thumbH * 4)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &pixelData, width: thumbW, height: thumbH,
                                  bitsPerComponent: 8, bytesPerRow: thumbW * 4,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cropped = cgImage.cropping(to: CGRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH))
        else { return .white }

        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: thumbW, height: thumbH))

        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        let count = CGFloat(thumbW * thumbH)
        for i in 0..<(thumbW * thumbH) {
            let base = i * 4
            r += CGFloat(pixelData[base]) / 255.0
            g += CGFloat(pixelData[base + 1]) / 255.0
            b += CGFloat(pixelData[base + 2]) / 255.0
        }
        return NSColor(deviceRed: r / count, green: g / count, blue: b / count, alpha: 1.0)
    }
}
