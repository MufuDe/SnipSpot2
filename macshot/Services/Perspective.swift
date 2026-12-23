import AppKit
import CoreImage

/// 四点透视校正：把随手框出来的任意四边形（梯形、斜拍、透视变形都行）拉直成正的矩形。
/// 走 Core Image 的 `CIPerspectiveCorrection`，是真正的单应性（homography）变换，不是简单拉伸。
enum Perspective {

    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    /// 顶点顺序固定：左上、右上、右下、左下
    enum Corner: Int, CaseIterable {
        case topLeft, topRight, bottomRight, bottomLeft
    }

    /// 校正。`quad` 是原图里的像素坐标，左上为原点、y 向下。
    static func warp(cg: CGImage, quad: [CGPoint], outSize: CGSize) -> CGImage? {
        guard quad.count == 4 else { return nil }
        let h = CGFloat(cg.height)
        // Core Image 是左下原点，y 要翻过来
        let pts = quad.map { CGPoint(x: $0.x, y: h - $0.y) }
        guard pts.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        // 退化四边形（面积≈0）直接放弃，避免 CI 出黑图
        guard abs(area(pts)) > 1 else { return nil }

        let ci = CIImage(cgImage: cg)
        guard let f = CIFilter(name: "CIPerspectiveCorrection",
                               parameters: [
                                "inputImage": ci,
                                "inputTopLeft": CIVector(cgPoint: pts[0]),
                                "inputTopRight": CIVector(cgPoint: pts[1]),
                                "inputBottomRight": CIVector(cgPoint: pts[2]),
                                "inputBottomLeft": CIVector(cgPoint: pts[3])
                               ]),
              var out = f.outputImage
        else { return nil }

        // CIPerspectiveCorrection 出来的尺寸按四点外接范围算，不可控，这里统一缩放到目标分辨率
        let ext = out.extent
        guard ext.width > 0.5, ext.height > 0.5 else { return nil }
        out = out.transformed(by: CGAffineTransform(scaleX: outSize.width / ext.width,
                                                    y: outSize.height / ext.height))
        let rect = CGRect(x: out.extent.minX, y: out.extent.minY,
                          width: outSize.width, height: outSize.height).integral
        return context.createCGImage(out, from: rect)
    }

    /// 默认输出尺寸（像素）：上下边的均值当宽、左右边的均值当高，
    /// 这样拉出来的比例跟原文档接近，不会明显被压扁或拉长。
    static func naturalSize(quad: [CGPoint], scale: CGFloat) -> CGSize {
        guard quad.count == 4 else { return CGSize(width: 100, height: 100) }
        let top = dist(quad[0], quad[1])
        let bottom = dist(quad[3], quad[2])
        let left = dist(quad[0], quad[3])
        let right = dist(quad[1], quad[2])
        let w = max(16, ((top + bottom) / 2) * scale)
        let h = max(16, ((left + right) / 2) * scale)
        return CGSize(width: w.rounded(), height: h.rounded())
    }

    static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }

    /// 鞋带公式算面积（看四边形是不是退化了）
    static func area(_ q: [CGPoint]) -> CGFloat {
        guard q.count >= 3 else { return 0 }
        var sum: CGFloat = 0
        for i in 0..<q.count {
            let a = q[i], b = q[(i + 1) % q.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }
}
