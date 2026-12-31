// 截图工具自测用：给任意窗口发几条滚轮事件，用来把「设置」页滚到要看的那一段。
//
// 为什么不用 key code 121 / AXScrollDownByPage：一截的设置页是 AXScrollArea，
// 这两种方式都翻不动；而 `osascript click at` 只能点、不能滚。
//
// 用法：
//   swiftc -O tools/scroll.swift -o /tmp/scroll      # 编一次就够了（产物不进仓库）
//   /tmp/scroll -10 900 500                          # 向下滚 5 格，光标定位到屏幕点 (900, 500)
//   /tmp/scroll 12 900 500                           # 向上滚
//
// 参数：1=每次滚动格数（负=向下） 2=光标 x 3=光标 y（屏幕点坐标，非像素）。
// 经验：设置页一次 ±10~12 比较合适，-16 会直接跨到下一段。
// 注意：光标位置必须在设置窗口内容区里，否则滚的是下面的窗口。

import CoreGraphics
import Foundation

let args = CommandLine.arguments
let amount = args.count > 1 ? Int32(args[1])! : -10
let px = args.count > 2 ? Double(args[2])! : 600
let py = args.count > 3 ? Double(args[3])! : 400
let steps = args.count > 4 ? Int(args[4])! : 5

CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: px, y: py), mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(120_000)
for _ in 0..<steps {
    CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    usleep(40_000)
}
