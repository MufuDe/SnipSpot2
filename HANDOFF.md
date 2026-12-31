# 交接单（给新会话的 AI 看）

> 换新会话时，先说一句「读 snipspot2 仓库的 HANDOFF.md，继续干活」即可接上。
> 这份文件只写「接手必须知道的东西」，功能细节看 README.md，改了什么看 UPSTREAM.md。

## 一、这是个什么项目

SnipSpot2 是 [sw33tLie/macshot](https://github.com/sw33tLie/macshot)（GPL-3.0）的 fork，macOS 截图 / 录屏工具，Swift + AppKit。

- 仓库：`~/Doubao/chats/2026-12-11/new-chat/snipspot2`
- 远端：`https://github.com/MufuDe/SnipSpot2`（PUBLIC，GPL-3.0）
- 当前线：0.6.x，最新 **0.6.88**（中文界面品牌已统一为「一截」）；作者 / 署名是 **MufuDe（陈德川）**，不是上游的 sw33tLie

## 二、用户的协作方式（很重要）

- 每次只做一小版，走完整流程：改代码 → 构建 → 装本机实测 → commit → tag → `gh release create` 发 DMG → 交付 → 末尾给下一项建议。
- 用户基本只回「开工」「按这个开工」。不要反复问细节，能自己决定就决定并说明理由。
- **所有新加的可见文案必须是中文**，翻译进 `macshot/zh-Hans.lproj/Localizable.strings`。漏了会回落英文，用户会当 bug 报回来（已经发生过两次）。
- 用户要的是实测证据（截图、版本号），不接受「应该可以」。汇报时也讲清楚哪里踩了坑。
- 用户讨厌遮罩、讨厌工具条挡住内容、讨厌点了没反馈的按钮。

## 三、构建与发版

```bash
# 改版本号（pbxproj 里共 6 处）
sed -i '' 's/MARKETING_VERSION = 0.6.5;/MARKETING_VERSION = 0.6.6;/g' macshot.xcodeproj/project.pbxproj

./tools/build.sh          # 约 2–4 分钟，产物落在仓库上一级：../SnipSpot2-X.Y.Z-universal.dmg
pkill -x SnipSpot2   # 进程名仍是 SnipSpot2（可执行文件名没改），只有 app 包名是「一截」
rm -rf /Applications/一截.app && cp -R build/Build/Products/Release/一截.app /Applications/
open -a "/Applications/一截.app"
```

- 签名身份只有 `IceLite Local Signing`（`B582A0BD05D39F01CB65467E28A7798EE9C9CE20`），`tools/build.sh` 里已写死，别改。
- 新增 `.swift` 直接丢进 `macshot/` 任一子目录就参与编译（Xcode file system synchronized group），**不用动 pbxproj**。
- 发 Release：`gh release create vX.Y.Z <dmg 绝对路径> --target main --title "SnipSpot2 X.Y.Z" --notes-file /tmp/relXXX.md`，必须在仓库目录里跑，notes 必须写文件。
- git push 经常 443 超时，要循环重试 3–5 次。

## 四、平时怎么测（本机 GUI 自动化）

小工具都在 `/tmp`（重启会丢，丢了用 swiftc 重编）：

| 工具 | 用途 |
| --- | --- |
| `/tmp/click x y` | 点一下 |
| `/tmp/dragto x1 y1 x2 y2` | 慢速拖拽出选区 |
| `/tmp/key <键码> [cmd]` | 8=C，36=Return，53=Esc |
| `/tmp/hold x1 y1 x2 y2` | 按下拖到位不松手（抓「拖拽中」的界面） |

- 屏幕 1512×982 pt；`screencapture -x` 出来的 png 是 3024×1964，**point = png / 2**。
- 状态栏菜单用 AppleScript 点：`click menu bar item 1 of menu bar 2`，然后按名字点菜单项。
- 沙盒早已去掉（0.6.5 起），app 可以直接写 `/tmp`、`/Applications`。
- 测试前 `pkill -f SnipSpot2`，并关掉设置窗口（会挡住测试区域）。

## 五、已经踩过的坑（别再踩）

1. `OverlayView` 是池化复用的，任何「本张截图的状态」都必须在 `reset()` 里清，否则上一张的状态带到下一张（0.6.4 那个「移动选区一开就灰」就是这原因）。
2. 图标缓存 key 要包含 alpha，否则禁用态命中有色缓存，看起来完全没变灰。
3. `open -a "snipspot2://capture"` 无效，要 `open "snipspot2://capture"`。
4. 全局 `tccutil reset ScreenCapture` 会把权限彻底搞丢，必须带 bundle id。
5. 直连 GitHub Releases 在国内只有几百 B/s（实测 379 B/s），下载必须走镜像（`gh-proxy.com` 实测 3.3 MB/s）。
6. macOS `zip` 打中文名会乱码，用 `ditto -c -k --sequesterRsrc` 或 `zip -r` 前先确认编码。
7. SnipSpot2 是辅助型 App（无 Dock 图标），`osascript … activate` 抢不到前台，`keystroke` 会打到豆包那边。**界面自动化一律用 `System Events` 点菜单项**（`click menu item "存储项目" of menu 1 of menu bar item "File" of menu bar 1`），不要靠快捷键。
8. 截图 overlay 窗口对 `screencapture` 不可见（sharingType），截出来的永远是桌面，别误判成「overlay 没起来」。编辑器窗口、保存面板是普通窗口，能截。
9. `LSUIElement = YES`：主菜单只在 App 真正处于前台时才显示，截图里永远看不到「文件 / 编辑」，别以为是没生效——用 AX 读 `name of menu items of menu 1 of menu bar item "文件" of menu bar 1` 才看得到。
10. **`/Applications/macshot.app` 残留实例会抢全局快捷键**：本机 13:59 起一直有个旧副本在跑，按 ⇧⌘S 会弹它的截图 overlay，看起来像「我们的快捷键被自己吞了」。排查任何「快捷键串味」先 `ps -ax | grep macshot` 看有没有第二份。
11. `xcodebuild test` 跑不了：scheme `macshot` 没配 test action（`Scheme macshot is not currently configured for the test action`）。单测只能靠改完手测，别在这上面耗时间。
12. **`/tmp/click`、`/tmp/dragto` 现在一跑就 `Trace/BPT trap: 5` 崩**（0.6.9 这轮开始）。改用自己写的 `/tmp/mouse.swift`（CGEvent）：`swift /tmp/mouse.swift click X,Y`、`drag X1,Y1 X2,Y2`（24 步慢拖）、`move X1,Y1 X2,Y2`（只移动指针不开按键，配合空格移动用）、`key 键码 [fn]`。坐标是**左下角原点**（AppKit），而 AX 给的 position 是左上角原点，换算 `y = 982 - y_ax`。
13. 状态栏菜单这样点才稳：先 `click menu bar item 1 of menu bar 2`（打开菜单），再 `perform action "AXPress" of (menu item "捕获区域" of menu 1 of menu bar item 1 of menu bar 2)`。直接 `click menu item ...` 只会把菜单关掉、动作不触发；按坐标点菜单项则取决于菜单实际弹出位置（AX 的 `position/size` 可以读到，0.6.10 实测是 `1091,43` 243×22）。
15. **合成事件会残留修饰键**，现象是「单键快捷键全部失效、⇧ 锁轴也不生效」，看着像功能坏了。用 CGEvent 连发 ⇧/⌘ 后若没释放，`NSEvent.modifierFlags` 会一直带 `maskCommand`（1<<20），而 `keyDown` 里「无 ⌘/⌥/⌃」的守卫就永远不过。诊断：`/tmp/modcheck` 打印当前 flags；复位：`/tmp/clearflags`（对 56/60/55/54/58/61/59/62 逐个 keyUp 再补一个空 flags 的 flagsChanged）。0.6.25 这轮为这一个问题白跑了五六轮。
16. **`W`（移动截图）只在非编辑态生效**：`isEditorMode` 为真时 `w` 被 `ToolShortcutManager.lookupAction(..., inEditor: true)` 解析成画笔类工具，`keyDown` 里 `if !isEditorMode` 直接把移动截图挡掉。要测 W 先确认当前没有工具被选中（工具条最左那个箭头图标不是紫色）。**但 `event.charactersIgnoringModifiers` 为空时也会静默无事发生**——合成键盘事件偶尔拿不到字符，重发即可。
17. 工具条按钮的坐标只能靠截图量：工具条是 chrome 面板里的自绘 NSView，AX 读不到子按钮；且工具条会随选区重新布局（并不总是左对齐选区）。测「按住按钮拖」这种交互，用 `drag` 从量化出来的按钮中心按下——量偏 20pt 就可能点到隔壁的 ✕ 直接把 overlay 关掉。
18. **`overlayDidConfirm` 里读 `controller.selectionRect` 一定是 `.zero`**：所有确认路径都在调 delegate **之前**先 `dismissConfirmedSelection()` → `dismiss()` → `overlayView?.reset()`，选区当场被清零。任何「需要知道刚才选在哪」的新功能（预览小窗、提示、统计）都得跟 0.6.27 一样，在 `dismissConfirmedSelection()` 里先把 `selectionRect + screen.frame.origin` 缓存到 controller 上再读缓存。这也解释了 0.6.9 为什么「算得对、跑起来永远在屏幕角」。

## 六、已经拍板的方向（不要再来回问）

| 议题 | 结论 |
| --- | --- |
| App Sandbox | **去掉**（0.6.5 已做），为了能自更新；沙盒数据由 `SandboxMigration.swift` 一次性搬回 |
| 更新机制 | 不走 Sparkle，直接查 GitHub Releases；应用内下载 + 自动替换 + 重启，直连慢自动切镜像 |
| 磁盘扩展名 | `.macshot` → **`.snipspot2`**（0.6.6 已做），读取端同时认旧扩展名 |
| 主仓 SnipSpot 1.x | **冻结**，SnipSpot2 是唯一主线；1.x 仓库只留一句「已冻结」说明 |

## 七、下一步待办（按优先级）

1. SnipSpot 1.x 仓库加「已冻结」说明（另一个仓，别在本仓改）。
2. ~~主菜单可见性~~ **已排除**：实测键盘事件确实到达 App（⌘W 关窗、⌘S 存工程都成），菜单项通过 `System Events` 点也能触发。之前「按键没反应」的真相是 `/Applications/macshot.app` 残留实例抢了全局快捷键，杀掉即好。
3. **「拖动选区跳」0.6.11 已按最终结论收口**：现在移动选区是开关式模式 + 增量位移 + 边界夹取，四角实测都能贴边、松开不退出、不再有「抓取点 offset 很大导致整块瞬移」。**如果还说跳**，剩下的怀疑点只有 `boundarySnappedMovedRect` 的窗口吸附（吸附模式为「窗口」时靠近别的窗口边缘会被吸过去，位移受 `boundarySnapRadiusPoints` 限制）。（历史：0.6.10 已按「选区被拖出屏幕」处理过一轮）：三处移动（按住选区拖 / 空格移 / 工具条「移动选区」按钮拖）都过了 `clampedSelectionToBounds`，选区不再能离开本屏。实测空格把选区推向右边，右边框停在屏幕内侧、手柄完整、尺寸不变。**如果用户还说跳**，下一个怀疑点：`boundarySnappedMovedRect` 的窗口吸附（吸附模式为「窗口」时，靠近另一个窗口边缘会被吸过去，位移量受 `boundarySnapRadiusPoints` 限制），以及从工具条按钮拖时抓取点在按钮上（offset 很大，1:1 跟手会显得整块瞬移）。
4. ~~预览小窗新位置没做 GUI 实测~~ **0.6.27 已实测收口**：原来确实一直是坏的——`overlayDidConfirm` 里读 `controller.selectionRect` 拿到的是 `.zero`。原因：确认路径（`overlayViewDidRequestQuickSave` 等）在回调 delegate **之前**就调了 `dismissConfirmedSelection()` → `dismiss()` → `overlayView.reset()`，选区已被清零，于是 `thumbnailOrigin` 永远拿不到 rect，四级策略全部回落成「屏幕角」。0.6.27 改成在 `dismissConfirmedSelection()` 里先把选区换算成屏幕坐标缓存（`OverlayWindowController.lastConfirmedScreenRect`），`AppDelegate` 优先用这份。
5. 长期悬着的：UserDefaults subsystem 改名（现在还是 `com.sw33tlie.macshot` 风格的 key 前缀，历史目录也是）、裸 F 键免 Fn、Windows 端同步。
6. **多屏定位 0.6.28 已改，但只验了单屏分支**：`AppDelegate.screen(containing:)` 按「与选区重叠面积最大」挑屏，`show(at:corner:on:)` 接这块屏；本机只有一块屏，副屏行为**没被真正验证过**。另外 `reflowThumbnails()` 仍固定用 `NSScreen.preferred` 把剩下的缩略图排到主屏角，多屏下关掉一个小窗会让副屏的窗跳回主屏——同样没法验。

## 八、0.6.58 已完成

- 贴边琥珀色线改成**按段自绘**（`EdgeLimitLineView` 不再用 layer 底色整条画，改成 `segments: [NSRect]` + `draw()`）。
  一条边只画「手柄与手柄之间」的两段，两角手柄、边中点手柄各留 8pt 空隙。以前线从手柄底下穿过去，像手柄被染色。
- 四角双重贴边不再叠成粗线：两条线的转角处各自留空，只画成「L」的两臂。
- **最大的坑（推翻 0.6.55–0.6.57 的判定方式）**：原来用位移判断「贴边」——
  `hitRight: rawDx > bounds.width - base.maxX + 0.5`，本质是要求「这一帧推得比允许的更多」。
  但选区被夹住以后手指已经贴在屏幕边、根本推不动，rawDx 恰好停在剩余距离以内（实测 -358 vs 允许 -362），
  于是拖到右下角只亮一条边、甚至一边都不亮。0.6.56 里「按方向键毫无反应」也是同一病根的另一面。
  现在统一成 `refreshMoveLimitLinesForCurrentRect()`：只看**结果**——这条边是否和屏幕边齐平，
  四条路径（移动选区拖动 / `nudgeMoveSelection` / 移动截图拖动 / `nudgeScreenshot`）都走这一个入口。
- 容差取 **3pt**：夹取后的选区不一定精确等于屏幕 `bounds`（实测底边差 2.5pt），0.5pt 判不出来。
- 改成状态式判定后每帧都会命中，所以气泡「已到屏幕边缘」加了 `moveLimitToastNotified` 门闩：一轮只说一次，
  离开边缘再贴上才再说（否则会每 0.9 秒弹一次）。
- `OverlayView.handleSize` 去掉 `private`：贴边线要按手柄位置分段，`OverlayView+ScreenshotMove.swift` 是另一个文件，`private` 读不到。
- 实测（0.6.58，本机 1512×982 pt，png/2）：
  - 右下角双贴边（移动选区）：底边橙色两段 154pt + 154pt，右边两段 84pt + 84pt，手柄处都有空隙 —— `/tmp/b1_cornerL.png`、`/tmp/b1_rightZ.png`；松手后两条线全消失（`b2.png` 里橙色像素计数为 0）。
  - 左上角双贴边：上、左两条边各 4pt 橙线同时亮（`/tmp/c1.png`）；松手消失（`/tmp/c2.png`）。
  - 移动截图路径拖到右边缘：右线两段 84pt + 84pt（`/tmp/e1.png`），松手消失。
  - 单边（底边）纯竖拖：两段 154pt + 154pt，中点手柄处留 16pt 空（`/tmp/z2_bottom.png`）。

## 八、0.6.57 已完成

- 「移动选区」也接上了贴边反馈：拖动框到屏幕边时亮琥珀色线，松手收线；方向键微调（`nudgeMoveSelection`）顶边时同样亮线并 0.4 秒自动收。现在三个入口（移动截图拖动 / 移动截图方向键 / 移动选区拖动与方向键）看到的是同一套反馈。
- 复用同一个坑的教训：`nudgeMoveSelection` 原来是 `guard clamped.origin != selectionRect.origin else { return false }`（已贴边就返回），贴边判定必须放在这个 guard **之前**，否则顶住的提示永远出不来——和 0.6.56 在移动截图上撞的是同一处。
- 实测（0.6.57）：点工具条「移动选区」(本机约 (284,646) pt) 后把框拖到最左 → 左侧橙色竖线 + 气泡「已到屏幕边缘」`/tmp/u1_zoom.png`；松手后线消失（边缘像素回到 (249,249,249)）`/tmp/u2_zoom.png`。

### 未做 / 待验：跨屏移动

- 原计划的「移动截图/选区跨到另一块屏幕」**没做**：本机只有一块内置屏（`system_profiler` 只报 Built-in Liquid Retina XDR，Main Display: Yes），`OverlayView.bounds` 就是这单块的坐标，跨屏行为无从验证。按「不许把没验证的说成已验证」的约定，这条留在这里，等有副屏时再动 `NSScreen.screens` 那一层。

## 八、0.6.56 已完成

- 方向键微调（`nudgeScreenshot`）顶到屏幕边时，和拖动一样亮琥珀色贴边线，并复用 0.9s 节流气泡「已到屏幕边缘」；键没有「松手」这个动作，所以线由 `scheduleMoveLimitAutoHide()` 在 0.4 秒后自己收起（每顶一次重新计时）。
- **踩到的坑**：`nudgeScreenshot` 原有一句 `guard realDx != 0 || realDy != 0 else { return false }`（已经贴边就别白重绘）。贴边状态下按方向键正好走进这个 guard 直接返回，亮线那段代码根本执行不到，第一版实测「按了毫无反应」。改成：先把 `hitLeft/hitRight/hitBottom/hitTop` 算出来，位移为 0 时也走 `updateMoveLimitLines(...)` 再 return —— 不动画面，但「顶住了」必须让人看见。
- 实测（0.6.56）：鼠标把整块拖到最左贴边后按一次 ←（此时位移被夹成 0）→ 左边缘橙色粗线亮起 + 气泡「已到屏幕边缘」`/tmp/t1_zoom.png`；1 秒后再截，线已自动收起（边缘像素从 (242,162,71) 回到纯白）`/tmp/t2_zoom.png`。

## 八、0.6.55 已完成

- 「移动截图」把整块拖到屏幕边时有了**贴边反馈**：沿顶住的那条边（左/右/下/上，可同时多条）亮一根 4pt 琥珀色粗线，位置在选区边框**内侧 2pt**；第一次顶住再配一句既有气泡「选区已到屏幕边缘」（复用 `showEdgeLimitToast()`，0.9s 节流）。
- **颜色必须是琥珀色而不是蓝色**：选区边框本身是紫色 (151,107,217)，第一版用 `systemBlue` 实测和边框糊在一起，看着就像「边框换了颜色」，等于没有反馈。画在边框外面也不行，同理。
- 实现：新文件 `macshot/UI/Overlay/EdgeLimitLineView.swift`（`hitTest` 返回 nil 的纯提示子视图），`OverlayView` 加 `moveLimitLines` 四根懒创建；`updateScreenshotMove` 里先把 clamp 前的 `rawDx/rawDy` 留下来，和 clamp 后比较判断顶住哪边（容差 0.5pt 防抖），交给 `updateMoveLimitLines(hitLeft:...)` 摆位/显隐；`endScreenshotMove` 与关闭模式时 `hideMoveLimitLines()`。
- 顺带确认：拖动本身的边界夹取 `dx = max(-base.minX, min(dx, bounds.width - base.maxX))` 早就存在（0.6.11 那轮加的），所以这一版补的只是「顶住了要让人知道」，不是修夹取。
- 实测（0.6.55）：整块拖到屏幕最左 → 左边缘出现橙色粗竖线 `/tmp/q1_zoom.png`；再拖到最下 → 底边出现橙色横线（像素采样 (226,146,56) = systemOrange）`/tmp/q2_bottom.png`。
- 测试路径备忘：工具条上「移动截图」按钮在本机固定约 (322,646) pt（选区 420,420→760,620 时），点它按钮变紫、出气泡「移动截图：拖动整块，框和画面一起走」。

## 八、0.6.54 已完成

- 「稍后中」加了常驻角标：卡片右上角一个深底白色小表（`drawDeferredBadge(in:)`，21pt，inset 7pt），只靠底部那行「稍后中」小字不够看。悬停时不画——那时右上角是图钉按钮，会打架。
- 目的就是让两种「卡片赖着不走」一眼可辨：**按住了**（角标 + 稍后中）vs **拖拽取消留下的**（什么都没有，只是倒计时在走）。
- 绘制全部走深底白线（`black 0.58` 底 + 白描边 + 白表针），白底截图和白底窗口上都读得出来。
- 实测（0.6.54）：悬停点「稍后」再移开 → 右上角出现小表 + 底部「稍后中」`/tmp/n2_zoom.png`；等 8 秒仍稳稳在（deferred 不自动消失）`/tmp/n3_zoom.png`；再点一次取消稍后 → 角标与「稍后中」同时消失、恢复普通态 `/tmp/n4_zoom.png`。

## 八、0.6.53 已完成

- 收 0.6.52 留下的尾巴：取消拖拽后卡片虽然保住了，但 `startDrag` 里已经 `dismissTask?.cancel()` + `stopCountdown()`，取消回来没人把计时接回去 —— 于是卡片像被偷偷点了「稍后」，一直赖在屏幕上。现在 `draggingSession ended` 的 `operation == []` 分支里补上：`isHovering` 就 `pauseAutoDismiss()`，否则 `scheduleAutoDismiss()`（该函数内部已自带 `!isDeferred` / `!isEditing` / 开关判断，不用重复判）。
- 行为现在是：拖出去当文件 → 落地成功才收起卡片；中途取消 → 卡片留着、提示收起、**自动消失的倒计时照常走**（光标还停在卡片上则继续暂停，移开才开始数）。
- 实测（0.6.53）：拖出去再拖回起点取消 → 卡片与提示都还在 `/tmp/m1_zoom.png`；把光标移开后卡片开始淡出 `/tmp/m2_zoom.png`；再过 5 秒完全消失 `/tmp/m3_zoom.png`。

## 八、0.6.52 已完成

- 两条手势现在第一帧就分得开：**往外甩** = 屏幕边缘蓝色光带（0.6.49–0.6.51）；**拖出去当文件** = 光标旁黑色小胶囊「拖到目标位置松手」，跟随光标（50ms 定时器挂 `.common`，否则拖拽进 event tracking mode 后就不跟手了）。
- 新增 `macshot/UI/Windows/ExportDragHint.swift`（`ExportDragHint.shared.show(text:)/hide()`），层级取 `CGWindowLevelForKey(.draggingWindow) + 2`（拖影在 500 层，`.popUpMenu` 实测会被别的 app 的高层窗口压住）。
- 顺手修掉一个真缺陷：`draggingSession(_:endedAt:operation:)` 原来**不管拖拽结果**一律 `dismiss()`，于是中途取消（Esc / 松在没人接的地方）也会把预览卡片弄丢。现在 `operation` 为空就只收提示、不动卡片。实测拖走再拖回起点松手，卡片仍在。
- 实测（0.6.52）：拖出去当文件途中，光标右下出现「拖到目标位置松手」`/tmp/l1_zoom.png`（压在拖影上方，中文正常）；松手未落到接收方 → 提示消失、卡片保留 `/tmp/l2_small.png`。
- 新本地化键：`"Drop to copy the file"` = 拖到目标位置松手 / 拖到目標位置鬆手。
- 测试工具新增 `/tmp/optool/dragback x1 y1 x2 y2 holdSec`：拖到目标停住、再拖回起点才松手，避免把 png 真丢进别的 app（用普通 `drag2` 测 exporting 会污染前台 app，本轮就吃过一次「误开文件选择框」的亏）。

### 发版网络（补充，0.6.51 起）

`git push` 报 `Error in the HTTP2 framing layer` 或 443 连不上时，**先换 HTTP/1.1 再重试**，不要只靠循环：
`git -c http.version=HTTP/1.1 push origin main`（0.6.51 循环 5 次全失败、换协议一次就成；tag 反而走 HTTP/2 就上去了，所以别把「tag 成功」当成「main 已推」）。

## 八、0.6.51 已完成

- 把「松手就甩掉」的位移阈值从 **12pt 提到 28.8pt**（`min(max(宽*0.12, 28), 34)`，卡片宽 240 → 28.8），轻拖挪位不再一松手就被甩掉。光带进度尺子 `dismissProgressDistance` 改成与阈值取同一值，于是「光带满格」正好等于「松手就走」，armed 白边出现的位置和真正的临界点对齐。
- 手感分区现在是这样：0–6pt 还没进甩出态；6pt 起光带淡亮；约 29pt 白粗边 + 双箭头（可松手）；不到 29pt 松手一律滑回原位。
- 实测（0.6.51，全部为实拍）：拖 15pt 松手 → 卡片滑回原位、不会被甩掉 `/tmp/i1.png`（旧阈值下这个距离已经飞了）；拖 20pt 中停 → 光带中等浓度 `/tmp/i2_left.png`；拖 100pt 停住 → 白边 + 双箭头 armed 态 `/tmp/j1_left.png`；松手 → 卡片与光带都消失 `/tmp/j2_left.png`。
- 方法备注：拖拽中间帧靠 `/tmp/optool/drag2 x1 y1 x2 y2 3.5`（拖到位后停住 3.5s），在停住期间截图才抓得稳；`screencapture` 后按像素取值可客观判断 armed（边缘像素接近纯白 = armed，偏蓝 = 未 armed），比肉眼看图可靠。

## 八、0.6.50 已完成

- 光带加了 **armed（已过线）态**：拖动量越过「松手就会甩掉」的临界点后，外沿细线变成 3pt 纯白、箭头加粗并补一个淡「拖影箭头」（像已经甩出去了）、光带整体再亮一档。等于一句「现在可以松手了」，不用再猜。
- 临界点的真实数值（从代码读出来的，不是估计）：`dismissCompletionThreshold = min(max(width*0.05, 8), 16)`，卡片宽 240 → **12pt**；`dismissProgressDistance = 阈值*1.4` → 16.8pt 时进度满格。所以朝外拖 12pt 松手就会甩掉，很容易误触。
- 实现：`SwipeAwayEdgeHint.show(on:towardLeft:intensity:armed:)` + `BandView.armed`（`didSet` 触发重绘）；controller 侧 `updateSwipeHint(progress:armed:)`，`armed` 由 `clampedOffset >= dismissCompletionThreshold(for:)` 现算，`beginDismissDrag` 传 false。
- 实测（0.6.50）：拖 9pt（未过线）→ 淡蓝细线单箭头 `/tmp/h1_left.png`；拖 60pt（过线）→ 白粗边线 + 双箭头 `/tmp/h2_left.png`；松手 → 卡片与光带一起消失、边缘干净 `/tmp/h3_left.png`。

## 八、0.6.49 已完成

- 把浮窗往屏幕外侧甩掉时，那一侧屏幕边缘出现一条**随拖动进度变亮的光带**（渐变 + 外沿细线 + 中部朝外箭头），让「往哪边甩、甩到什么程度算甩出去」看得见。松手/取消/收起一律 `hide()`。
- 实现：新文件 `macshot/UI/Windows/SwipeAwayEdgeHint.swift`，一个 borderless `.nonactivatingPanel`（`.floating`、`ignoresMouseEvents`、`.canJoinAllSpaces/.stationary/.ignoresCycle`、`backgroundColor = .clear` + `isOpaque = false`），宽 92pt 贴屏边，内含 `BandView`；controller 侧 `edgeHint` + `updateSwipeHint(progress:)` 接在 `beginDismissDrag`(0.12) / `updateDismissDrag`(随 progress) / `endDismissDrag` / `cancelDismissDrag` / `dismiss`。
- **最大的坑（花了整轮）：「画不出来」其实是「白色画在白底上看不见」**。一开始用白色渐隐（0.6.45 白细线、0.6.47 白胶囊同一个病根），屏幕左边缘正好压在白色侧边栏上，于是怎么调 alpha 都像没生效；期间还误判成「透明窗口 + NSGradient 不参与合成」，试了 `.screenSaver` 层级、`isOpaque=true` 红底、视图内 `r.fill()` 红块——后两个都能看到，说明绘制和合成本来就是好的，只是透明底上的白色光带被白底窗口吃掉。定案：光带改成 `NSColor.systemBlue` 系（蓝在白底和深底上都读得出），箭头先描一道黑色半透明底、再描白线。
- 另一个自查点：`BandView` 早先只在创建时 `draw` 一次（只更新 intensity 不重绘），已改成 `didSet { needsDisplay = true }` 双保险。
- 实测（0.6.49）：向左拖浮窗，起拖即出现淡蓝光带、拖近左边缘变亮变大；松手越过阈值 → 浮窗收起、光带同时消失。证据 `/tmp/g1_left.png`（起拖）、`/tmp/g2_left.png`（拖到左边缘、卡片浮在光带上）、`/tmp/g3_left.png`（松手后光带与卡片都没了）。

## 八、0.6.48 已完成

- 悬停时**按住 ⌃** 临时放大浮窗（居中、最多到屏可用区 72%），松开回原位原尺寸；放大期间不倒数、`moveTo()` 也不拽它。
- **空格方案被实测否掉**：面板是 nonactivating、本机也没给「一截」辅助功能/输入监控权限，`NSEvent` 全局 `keyDown` 监视器收不到空格（按下去毫无反应）。改用 ⌃ 是因为修饰键状态 `NSEvent.modifierFlags` 不需要任何权限（同 0.6.42 的 ⌥ 改写）。⌥ 已占给拷贝文件、⌘ 会撞系统快捷键。
- 实现：`magnifyRestoreFrame` + `setMagnified(_:)` + `applyMagnifiedFrame(_:)`（直接 `window.setFrame` + `thumbnailView.setThumbSize(size)` + 设 view frame，**不走动画**）；`startMagnifyPoll()/stopMagnifyPoll()` 60ms Timer 轮询 `NSEvent.modifierFlags.contains(.control)`，悬停时开、离开且未放大时关；`moveTo()` 加 `guard !isMagnified`。
- **关键坑**：`ThumbnailView.thumbnailDrawRect` 用固定的 `thumbSize`，而 `controlScale` 用 `bounds`。只改窗口大小 → 按钮按 bounds 放大、卡片还按旧 thumbSize 画，整块错位糊在一起。必须同步 `thumbSize`（`private let` 已改 `private var` + `setThumbSize()`）。
- 实测（0.6.48）：悬停按 ⌃ → 卡片 240×160 → 约 625×416 居中、内容清晰；松开 → 一秒内回原位；移开等 7 秒按默认 5 秒正常消失。

## 八、0.6.47 已完成

- 浮窗底部中间新增「稍后」胶囊（`ThumbnailView.drawLaterPill(in:)`，在铅笔和上传两个角按钮之间，固定在 `r.minY + scaled(8)`）：点一下这张预览不再自动消失，底部变常显「稍后中」；再点一次恢复自动消失。
- 与「固定」的区别：固定是转成常驻贴图；稍后只是这张预览先不走，形态不变、可拷贝/存储/编辑，各张独立。
- 实现：`FloatingThumbnailController.isDeferred` + `toggleDeferred()`；`scheduleAutoDismiss()` 里 `guard !isDeferred else { return }`；`ThumbnailView.isDeferred`（didSet 重画）、`onLater`、`laterBtnRect`（已加进 `actionButtonRect` / `mouseMoved` 的命中列表和 `mouseUp` 分支）。
- 新键：`Later`（稍后/稍後，与「检查更新」菜单里已有的 `Later` 同文案）、`Keeping`（稍后中/稍後中）。
- 三个坑：① 常显小标一开始画不出来——绘制代码在 `guard isHovering else { return }` 之后，抽成 `drawLaterPill` 并在守卫前单独调用；② 半透明白胶囊在白底截图上隐形，非悬停态改黑 0.55 底 + 白字；③ 胶囊原先跟着「拷贝/存储」堆浮动，点偏会点到存储（弹出选文件夹面板），改成固定底边居中。
- 实测（`thumbnailAutoDismiss=3`）：悬停出现「稍后」→ 点击 → 移开等 8 秒卡片仍在、常显「稍后中」→ 再点 → 移开等 5.5 秒卡片正常飞走。测完 `thumbnailAutoDismiss` 键已删除（回默认 5 秒）。
- 工具：新编 `/tmp/optool/mv x y`（CGWarpMouseCursorPosition + 补发 mouseMoved 才能触发悬停）；定位卡片用「悬停时卡片被压暗」做灰度扫描，稳定拿到 520..761 × 628..788，`稍后` 点 (640,769)。

## 八、0.6.46 已完成

- 浮窗数量上限 **3 张**：`AppDelegate.showFloatingThumbnail` 末尾 append + show 之后，`visible = thumbnailControllers.filter { !$0.isSuspended }`，`count > 3` 时把最早的逐个 `removeAll` + `dismiss()`，并 `InfoHUDController.shared.show(L("Older previews are in History"))`。
- 收起不等于丢：每张截图在弹浮窗前就已由 `overlayDidConfirm` 写进 `ScreenshotHistory`（顺序是先 `add` 再 `DispatchQueue.main.async { showFloatingThumbnail }`）。
- 新键 `"Older previews are in History"` = 较早的浮窗已收进历史 / 較早的浮窗已收進歷史。
- 实测：`--no-thumbnail-auto-dismiss` 启动、`thumbnailCorner=bottomRight`，连截 3 张 → 3 张浮窗；截第 4 张 → 仍 3 张 + 底部 HUD 文案；`history/index.json` 里这 4 张**全在**（时间戳 819877219/226/234/242），确认被收起的只是浮窗。
- 测试后已把 `thumbnailCorner` 复位成 `nearCapture`，并以正常参数（不带 `--no-thumbnail-auto-dismiss`）重启。
- 网络坑依旧：本轮 `git push` 第一次 `Failed to connect ... 75037 ms`，重试即成；`git ls-remote` 连失两次（`Operation too slow` / 443 超时），改用 `gh api repos/MufuDe/SnipSpot2/commits/main --jq .sha` 核对远端 = `0b7e7d1`。

## 八、0.6.45 已完成

- 浮窗消失前的**倒计时进度条**：最后 1.6 秒在卡片底边画「深色轨道 + 白色进度」，长度 = 剩余比例（`ThumbnailView.dismissProgress`，controller 里 `startCountdown/stopCountdown` + 50ms Timer）。只在最后一段才起 Timer（`countdownStartTask` 先按 `remaining - 1.6s` 延后）。悬停 `pauseAutoDismiss()` 会 `stopCountdown()` 并把进度清掉。
- **踩坑**：第一版只画白线，在偏白截图上完全看不见 —— 必须带深色轨道。

实测（0.6.45）：保存后约 3.8 秒进度条近满格，约 4.3 秒明显缩短，约 5 秒卡片飞走。

**没验到的**：悬停时进度条消失（代码成立，但本轮截屏误触卡片左下角「编辑」打开编辑器，没拍到干净对照帧）。

## 八、0.6.44 已完成

- 浮窗「位置」设置真正生效：`FloatingThumbnailCorner` 加 `nearCapture`；设置 → 捕获 → 预览 → 位置 五项（截图附近 / 右下 / 左下 / 右上 / 左上），值存 `thumbnailCorner`（`nearCapture` = 默认）。**以前四角只是"贴选区放不下时的退路"，选了没用**。
- `showFloatingThumbnail` 里 `corner == .nearCapture` 才走 `thumbnailOrigin(near:)`，否则直接落角；`reflowThumbnails` 把 `nearCapture` 的窗排除出角落堆叠列，只按屏幕边界夹一下；`FloatingThumbnailCorner.direction(for:size:in:)` 按落点推滑入/滑出方向。`thumbnailEditorDidClose` 里 nearCapture 回落右下。
- 本地化新增 `"Near capture"`（截图附近 / 截圖附近）。

实测（0.6.44）：下拉五项且选中「截图附近」；默认在屏幕中部截 260×160 → 浮窗贴选区正下方；改「右下」后在左上角截 → 浮窗在右下角；改「左上」在下方截 → 浮窗在左上角；自动隐藏默认 5 秒（1.8s 在、7.3s 消失）；悬停 9 秒不消失、移开 6.5 秒后消失；先截 A 隔 4.5 秒截 B → A 按自己 5 秒消失而 B 仍在（计时器各自独立）。

**没验到的**：「固定」转贴图后不自动消失（贴图无计时器，属既有行为）本轮没做实测，别在汇报里当已验证。

工具坑：`/tmp/mouse`（drag/move/key）本轮起 `Trace/BPT trap: 5` 全崩，改用新编的 `/tmp/optool/drag x1 y1 x2 y2`（源码 `/tmp/optool/drag.swift`，hidSystemState 源 + warp），按键改用 `osascript -e 'tell application "System Events" to key code 36'`。另外合成点击**落到浮窗外面**会直接点到下层的 app 里（曾误触聊天输入框）——点之前先量准浮窗边界。

## 八、0.6.43 已完成

- 「拷贝文件」落地的文件不再用 `TmpScratchDirectory`（那个目录启动 5 分钟后被 `ScratchDirectoryCleaner` 清空，拷了文件过一会儿/重启后粘出来是坏链接）。新增 `macshot/Services/ClipboardFileBacking.swift`：写到 `~/Library/Caches/<bundle-id>/clipboard/<UUID>/<文件名>`，**保留 7 天**；`LaunchCleanup` 注册 `ClipboardFileBackingCleaner` 按 7 天扫。拖拽/共享那条路继续用 5 分钟 scratch。
- `FloatingThumbnailController.copyFileToPasteboard()` 改调新加的 `makeClipboardFileURL()`；`makeCurrentImageFileURL()` 保持原用途（打开方式/共享/快速预览）。

实测（0.6.43）：⌥ 点「拷贝文件」→ HUD「已拷贝文件」，剪贴板路径为 `~/Library/Caches/io.github.mufude.snipspot2/clipboard/<UUID>/Screenshot ….png`，`file` = `PNG image data, 500 x 280`；往同目录塞一个 12/10 的旧目录后重启 app，旧目录被清、新拷的文件保留。

踩坑：`git push origin main` 可能返回 “Everything up-to-date” 但远端没动（那次实际没推上去）——推完必须 `git ls-remote origin refs/heads/main` 核对，别信输出。

## 八、0.6.42 已完成

- 卡片正面「拷贝」按钮支持 **⌥**：按住 ⌥ 时按钮文案变「拷贝文件」，点下去走 `copyFileToPasteboard()`（写临时 PNG → 剪贴板放 **file URL** → HUD「已拷贝文件」）；不按 ⌥ 仍是老行为（图片数据）。逻辑与右键「拷贝文件」共用同一个 private 方法 `copyFileToPasteboard()`，`contextCopyFile` 也改成调它。
- `draw` 里 `maxTitleW` 把 "Copy File" 也算进宽度，按钮宽度不会因文案变长而截字。

实测（0.6.42）：按住 ⌥ → 「拷贝文件 / 存到桌面」；⌥ 点 → HUD「已拷贝文件」+ `clipboard info` 为 **«class furl», 150**，路径 `file` 判定 `PNG image data, 500 x 280`；松手恢复「拷贝 / 存储」，单击「拷贝」→ 剪贴板为 «class PNGf» / TIFF picture 等图片类型。

## 八、0.6.41 已完成

- 预览卡片右键菜单「拷贝」下面新增 **「拷贝文件」**：`makeCurrentImageFileURL()` 把图写成临时 PNG（`TMPDIR/macshot-share/<UUID>/`），再把 **file URL** 写进剪贴板（`pasteboard.writeObjects([url as NSURL])`），HUD「已拷贝文件」后关卡片。解决「⌘C 拷的是图片数据，贴进访达粘不出文件」。

实测（0.6.41）：菜单 拷贝 ⌘C / 拷贝文件 / 存储 / 存到桌面 / 存储为…；点「拷贝文件」→ HUD「已拷贝文件」；`osascript -e 'clipboard info'` 返回 **«class furl», 150**；取路径 `file` 判定 `PNG image data, 500 x 280`。

## 八、0.6.40 已完成

- 预览卡片**右键菜单**（`FloatingThumbnailController.showContextMenu`）新增两项：
  - **「存到桌面」**（在「存储」下面）→ 复用 `onSaveToDesktop`，一次性、不改默认目录、HUD「已保存到桌面」；
  - **「显示存储文件夹」**（在「存储为…」下面）→ `NSWorkspace.selectFile(nil, inFileViewerRootedAtPath: SaveDirectoryAccess.displayPath)`，**只在 `hasConfiguredDirectory` 为真时出现**。

实测（0.6.40）：右键菜单顺序为 拷贝 ⌘C / 存储 / 存到桌面 / 存储为… /（有目录时）显示存储文件夹 / 在编辑器中打开…；点「存到桌面」桌面出现 png + HUD「已保存到桌面」+ 卡片关闭；把目录设成 `/private/tmp` 后点「显示存储文件夹」，访达直接开在 `tmp`。

**推翻旧结论**：HANDOFF 里「卡片窗口 AX 探不到、右键弹不出菜单」**是合成事件写法的问题，不是 app 的问题**。`CGEvent(mouseEventSource: nil, …)` 发到别的进程会被丢；换成 `CGEventSource(stateID: .hidSystemState)` + `CGWarpMouseCursorPosition` + down/up 就正常。另外 `/tmp/mouse` 在菜单弹出时会 `Trace/BPT trap: 5` 崩溃，点菜单项改用 `/tmp/optool/click <x> <y>`、右键用 `/tmp/optool/rclick <x> <y>`、⌥ 点击用 `/tmp/optool/optclick <x> <y>`。

## 八、0.6.39 已完成

- **⌥ 点预览卡片的「存储」＝这次存到桌面**，不改记住的存储目录：`ImageSaveService.saveOnce(_:to:)`（不碰 `SaveDirectoryAccess`）+ `FloatingThumbnailController.onSaveToDesktop` + `AppDelegate.saveThumbnailImageToDesktop` → HUD「已保存到桌面」。
- 按住 ⌥ 时按钮文案实时变「存到桌面」（`saveTitle = optionDown ? L("Save to Desktop") : L("Save")`）。

实测（0.6.39）：按住 ⌥ 按钮显示「存到桌面」；⌥ 点 → 桌面出现 png + HUD「已保存到桌面」+ 卡片关闭，而 `saveDirectory` 仍是 `~/Pictures`。普通「存储」行为未变。

**两个坑（很值钱）**：

1. **卡片是 nonactivating 面板，`flagsChanged` 收不到**。只写 `flagsChanged` 的话按住 ⌥ 按钮文案不会变。解法：hover 时挂 `NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged)` + 本地监视器，`mouseExited` 和 `deinit` 里都摘掉。
2. **`CGEvent(mouseEventSource: nil, …)` 发的合成点击在别的 app 上无效**（连点「拷贝」都没反应，曾误判成代码 bug）。可用写法：`CGEventSource(stateID: .hidSystemState)` + `CGWarpMouseCursorPosition` + 带 `.maskAlternate` 的 down/up。工具留在 `/tmp/optool/optclick <x> <y>`；判断 ⌥ 时除了 `event.modifierFlags` 还要看 `NSEvent.modifierFlags`。

## 八、0.6.38 已完成

- **「保存操作」和「存储文件夹」联动**：`saveActionPopup` 下面加一行 11pt 灰字（`saveHintLabel`），按三种状态换文案：
  - 询问保存位置 → 「每次存储都会弹出保存面板，文件名和位置都由你选。」并把「存储文件夹」整行（路径框 + 浏览… + 清除）**变灰disabled**；
  - 保存到默认文件夹且**未设目录** → 「还没设目录：第一次存储会询问一次，之后静默存到那个目录。」；
  - 已设目录 → 「存储会直接写进上面这个目录，不再询问。」。
- `refreshSaveActionRow()` 在 `loadSettings` / `saveActionChanged` / `refreshSavePathField` 三处调用；「清除」只在真的设了目录时可点。

实测（0.6.38）：三种状态各截一张，切换「询问保存位置」时三个控件确实一起灰掉，选 `/private/tmp` 后小字变成「直接写进上面这个目录」、「清除」恢复可点；测完点「清除」回到「未设置」，`saveAction` 仍是 0。

**小坑**：`NSTextField(wrappingLabelWithString:)` 塞进 `indented(...)` 后行高随文字换行变，刚切换过状态再按旧坐标点「浏览…」会点空，坐标要重量。

**发版网络坑（这次比较绕）**：`20.6.7.17` 用了几分钟就劣化成 000，换回 `20.27.177.113` 后 `dscacheutil` 却解析出 `20.247.166.64`（机器上大概有 DNS 代理/VPN 在劫持），而 `20.247.166.64` 实测 200/0.76s 可用，直接 push 就成功了。**结论：`/etc/hosts` 里写的 IP 和系统实际解析出来的可能不一致，这时别死磕 hosts，先用 `--resolve` 验一下实际解析到的那个 IP，能通就照常 push。**

## 八、0.6.37 已完成

- **「存储文件夹」可以清除了**：设置 → 捕获 → 输出（该区块在这一页很下面，滚动条 value ≈ 0.40 才看得见）里，「存储文件夹」行多一个「清除」按钮 —— `SaveDirectoryAccess.clear()` 删掉 `saveDirectory` / `saveDirectoryBookmark` 两个键，下次存储重新弹「选取文件夹」。
- **没配置目录时显示「未设置（首次存储时询问）」**（灰色），不再显示 `displayPath` 骗人的 `~/Pictures` 回落；工具条「存储」按钮的悬停提示同理，没选过目录时显示「询问位置」。
- 顺带补上 0.6.36 没验到的那条：截图 → 存储 → 面板弹着时**卡片仍在**；面板点取消 → **卡片原样保留、无「已保存」**。

实测（0.6.37，带 `--no-thumbnail-auto-dismiss`）：iCloud 云盘目录 → 点「清除」→ 变「未设置」，偏好文件里两个键消失；截图点存储 → 面板 + 卡片同屏；取消 → 卡片在；再存储 → 跳 `/tmp` 选取 → HUD「已保存」+ 卡片消失 + 文件落在 `/private/tmp/Screenshot 2026-12-25 at 10-56-16.png`（已删）。测试后再次清除，本机停在「未设置」。

**坑（纠正 0.6.35/0.6.36 的错判，重要）**：这个 app **不是沙盒应用**（entitlements 只有 `com.apple.security.files.user-selected.read-write`）。偏好真身是 `~/Library/Preferences/io.github.mufude.snipspot2.plist`；本机恰好有同名容器目录，于是 `defaults read io.github.mufude.snipspot2` 自动读容器里那份旧文件（Dec 24、没有 save 键），看起来像「键不存在 / 只在 cfprefsd 内存里」。要读真值用 `plutil -p ~/Library/Preferences/io.github.mufude.snipspot2.plist` 或 `defaults read ~/Library/Preferences/io.github.mufude.snipspot2`。

## 八、0.6.36 已完成

- **点「存储 / 存储为…」不再先把卡片关掉**：0.6.35 及以前，按下按钮的同一拍就 `dismiss()`，然后才弹面板——面板到写完这段空档屏幕上什么都没有，中途取消还白丢一张预览。现在 `FloatingThumbnailController` 里 `view.onSave`、`contextSave()`、`contextSaveAs()` 三处去掉 `dismiss()`；`AppDelegate.saveThumbnailImage(_:onSaved:)` / `saveThumbnailImageAs(_:onSaved:)` 新增回调，在 `completion(true)` 分支里播声音 → HUD「已保存」→ 才 `onSaved()`（即关卡片）。失败 / 取消 → 卡片原地不动。「拷贝」不变（同步，即时关卡片 + 「已复制」）。

实测（0.6.36，/Applications/一截.app，带 `--no-thumbnail-auto-dismiss`）：点「存储」→ 卡片留到「已保存」浮出那一刻才消失，落地文件在 `~/Library/Mobile Documents/com~apple~CloudDocs/`（测试图已删）。**没验到「取消保存后卡片保留」**：本机保存目录已被记住（0.6.35 那次选目录时写入），之后点「存储」直接静默保存、不再弹面板，取消路径无从复现；想复现得先清掉那个目录缓存，而 `saveDirectory` / `saveDirectoryBookmark` 两个键在容器 plist 和 `defaults read io.github.mufude.snipspot2` 里都读不到（疑为 cfprefsd 内存态 / security-scoped bookmark 另存）。

**顺手办的清理**：按用户新规则「打出新包即清旧包」，把项目目录里 40 个历史 DMG（0.1.0–0.6.35，共 525 MB）全删了，只留 `SnipSpot2-0.6.36-universal.dmg`；上游 `SnipSpot-*.dmg` 若干（22 MB）未动（不属于我们自己的产物）。

## 八、0.6.35 已完成

- **预览卡片的「拷贝」「存储」成功后浮出轻提示**（复用 `InfoHUDController`）：拷贝成功 → 「已复制」；存储 / 另存为成功（`ImageSaveService` 的 `completion(true)`）→ 「已保存」。失败仍走原来的错误弹窗，不浮这句。「固定到屏幕」没加：贴图窗口本身就是可见反馈。

实测（0.6.35）：点「拷贝」→ 卡片消失 + 底部「已复制」，2 秒后提示自行消失；点「存储」（当前设置是「每次问我存哪」）→ 选目录 + 选取文件夹 → 浮出「已保存」，落地文件确认存在于 `~/Library/Mobile Documents/com~apple~CloudDocs/Screenshot 2026-12-25 at 09-44-04.png`（验证后已删）。

**坑（量坐标/找文件必看）**：这台机器桌面/文稿同步在 iCloud，`find ~ -not -path "*/Library/*"` 会把 `~/Library/Mobile Documents/com~apple~CloudDocs` 一起过滤掉，于是「保存成功但找不到文件」是假象。找落地文件必须把 Mobile Documents 算进去。

**网络坑（0.6.35 发版时踩到）**：`20.200.245.247` 这次 0/3（`github.com` 首页偶发 200，但 `/MufuDe`、`/login` 全 000，git 连接 75s 超时）。按排障手册 §1 判成「IP 劣化」而不是「热点抖动」：串行测速 20.27.177.113 / 20.205.243.166 / 20.6.7.17 均 3/3，遂备份 hosts（`/tmp/hosts.bak.HHMMSS`）→ osascript 提权改回 `20.27.177.113` → `dscacheutil` 验证解析一致 → main 与 tag 一次推成功。**手册里「首页 200 就算正常」要修正心眼：单看首页会误判，必须再打一个仓库路径。**

## 八、0.6.34 已完成

- **轻提示组件 `macshot/UI/Windows/InfoHUDController.swift`**（新增）：`InfoHUDController.shared.show("文字")`，黑色半透明圆角胶囊 + 白字，1.6 秒后自己淡出。`nonactivatingPanel` + `ignoresMouseEvents` + `.statusBar` 层 + `.canJoinAllSpaces`，不吃鼠标、不抢焦点、不挡内容、没有灰底遮罩。以后「操作生效了但屏幕上看不出」的场合都复用它。
- **关预览有回执**：`dismissAllThumbnails()` 结束时 `show(String(format: L("Closed %d previews"), count))`，文案「已关闭 N 个预览」（简繁都有，其它语言回落英文 key）。
- **全局快捷键 ⌃⌥W**：`HotkeySlot.dismissPreviews = 17`（keyCode `kVK_ANSI_W`、`controlKey|optionKey`），`registerAll` 多一个 `dismissPreviews:` 参数，AppDelegate 里接到 `dismissAllThumbnails()`；菜单项也 `applyMenuShortcut`。**没选 ⇧⌘W**：那是 Safari 等应用的关窗，全局抢会出事。

实测（0.6.34，带 `--no-thumbnail-auto-dismiss`）：连截 3 张 → 按 ⌃⌥W → 3 张全消失 + 底部浮出「已关闭 3 个预览」→ 2.5 秒后已自行消失；菜单实拍显示 `关闭所有预览  ⌃⌥W`，无预览时整项灰掉。

未验证：设置 → 快捷键 列表里这一项的实际外观（`HotkeySlot` 是 `CaseIterable`，理论上会自动出现）。

## 八、0.6.33 已完成

- **状态栏菜单新增「关闭所有预览」**（`AppDelegate.dismissAllThumbnails()`，菜单项在「显示 / 隐藏贴图」之后，图标 `rectangle.stack.badge.minus`）：一次性 `dismiss()` 掉所有预览，空栈时该项置灰。中文本地化写进 `zh-Hans` / `zh-Hant`（`"Dismiss All Previews"`），其它语言回落英文 key。
- 实测（带开关连截 3 张）：菜单项 `enabled = true` → 点掉后 3 张全消失、应用未崩 → 再开菜单 `enabled = false`。

**上一版给的「手动拖过的卡片钉住位置」这个建议作废**：查代码确认卡片没有「手动挪位置」——按住拖动是关闭手势（往角落拖淡出），拖出去是拖成文件，位置只能由程序算。所以不存在「用户摆好的位置被重排打乱」，改成做清空入口。

## 八、0.6.32 已完成

- **`reflowThumbnails()` 复用换列落位**：原来每一项都无条件按「角落一列、逐张往下」摆放，排不下也硬排（关掉一张后 8 张会重新压成一列）。现在每张先按光标位置算出候选点，再走 `Self.avoidingOverlap(...)`，占位表用本次已排好的 `placed`，落不下就自动去旁边开列，跟新预览的规则完全一致。

实测（0.6.32，带 `--no-thumbnail-auto-dismiss`）：
- 8 张并存：角落列 5 张 + `x 490pt` 列 3 张。用像素量角落列：5 张每张高 160pt、间距 168pt、顶端 134 到底端 966，完全不重叠（方法是把别的窗口隐掉，让卡片落在壁纸上再用亮度掩膜按行剖面切段，见下条坑）。
- 点掉中间一张的 ✕ 后重排：剩下 5 张在角落列重新排开，间距仍 168pt、无重叠。

坑（重要）：`moveTo` 带动画，关窗后 1.8 秒截图量到的还是**过程中**的位置（曾误判成「卡片挤到 x 1200 重叠」），要等 2 秒以上再截图。另外卡片落在白色窗口上时亮度掩膜失效，量坐标前先 `cmd+opt+H` 把别的窗口隐掉，量完 `tell application "System Events" to set visible of every process whose visible is false to true` 还原。

仍未验到：**副屏**（本机单屏）。

## 八、0.6.31 已完成

- **`avoidingOverlap` 加两级退路**：原来只会沿竖直方向（先下后上）找空地，整列排满就「保持原位」——新预览直接压在旧预览上。0.6.31 起：原列找不到 → 去左右两侧开新列（列宽 `size.width + 8`），每列都从底边 `minY` 重新往上找 → 两侧列也满了才回到原位。`columnIsFree` 走 16pt 步进，整屏塞满 30 张时实测 0.001s，不会卡。

实测（0.6.31，/Applications/一截.app，带 `--no-thumbnail-auto-dismiss` 连截 6 张，选区同为 480,560–730,700）：
- 前 4 张在 `x 490pt` 原列自下往上排；
- 第 5 张原列放不下，落到**左侧新列 `x 240pt`、贴屏幕底部**（与几何脚本预测的 242 一致）；
- 第 6 张顺着新列往上叠；6 张全部不重叠。

几何自测 `/tmp/avoid2_test.swift`（与实现同构）：空屏原样；原列满 5 张 → `x 242,y 16`；左右两列都满 → `x 738`；整屏满 30 张 → 原样返回 0.001s。

仍未验到：**副屏**（本机单屏）；也**没主动去试「十几张全屏塞满」**，只到 6 张 + 脚本模拟 30 张。

## 八、0.6.30 已完成

- **验收用启动开关 `--no-thumbnail-auto-dismiss`**：新增 `macshot/Capture/LaunchFlags.swift`，直接读 `ProcessInfo.processInfo.arguments`（绕开 UserDefaults，原因见下节）；`FloatingThumbnailController.scheduleAutoDismiss()` 里 `guard !LaunchFlags.disablesThumbnailAutoDismiss else { return }`。带上参数预览永不自动消失，不带参数行为完全不变（默认仍 5 秒，或设置里的秒数）。**只有验收用，没有进设置界面**（用户偏好：可见文案要中文，且这属于测试设施，不该出现在 UI 里）。
- 目的：0.6.29 遗留的「两个预览同时在屏」这个集成场景验不出来，加了开关才验得到。

启动方式：`open -a "/Applications/一截.app" --args --no-thumbnail-auto-dismiss`（`pgrep -fl SnipSpot2` 能看到参数）。

实测（0.6.30，/Applications/一截.app，均以开关启动）：
1. **开关生效**：连截两张，20 秒后两张都还在（`/tmp/t30a.png` 截图、`/tmp/t30b.png` 20 秒后，两图一致）。
2. **避让在应用内验到（不再是单独跑的几何脚本）**：第一张（选区 480,560–730,700）落在下方 `x 490..731 / y 707..867`；第二张（选区 480,560–770,700，base x 530）本该也在 `y 707..867`，相撞后被挪到**正上方** `x 529..772 / y 532..691`，留 16pt 间隙、不重叠——与 `/tmp/avoid_test.swift` 预测一致。
3. **重排验到**：点掉上面那张左上角 ✕（`550,556`），剩下那张自己回到角落，无闪无跳、应用未崩（`/tmp/t30e.png`）。
4. **默认行为没坏**：不带参数重启后截一张，1.5 秒时小窗在选区下方 `~495..730 / 705..842`，8 秒后已消失（`/tmp/t30f/g.png`）。

仍未验到：**副屏**（本机只有一块屏，`reflowThumbnails()` 的按屏分组只走到单屏分支）。

## 八、0.6.29 已完成

- **`reflowThumbnails()` 按屏分组**：先按「小窗当前所在屏」（`screen(containing: c.windowFrame)`）分组，各屏用自己的 `visibleFrame` 从各自角落往下排，多屏下关掉一个预览不会再把副屏的窗拽回主屏。
- **新预览避让已有预览**：新增 `AppDelegate.avoidingOverlap(origin:size:occupied:in:padding:)`。落点跟屏上已有小窗相撞时，先沿着竖直方向往下找第一块空地（16pt 步长），到底了再往上找；实在塞不下就保持原位（不会死循环）。`nextThumbnailY` 也加了 `on screen:`，堆叠起点只看同一块屏上的窗。

实测（0.6.29，/Applications/一截.app）：
- 单窗放置三情形回归全过：大选区 500,300–900,540 → 下方 661/547；贴底小选区 600,700–780,820 → 右侧 790/699；近全屏 60,60–1450,900 → 选区内右下角 1198/728（理论 1198/728，一分不差）。
- 避让算法用同构副本单独跑了几何自测（`/tmp/avoid_test.swift`）：无占位原样返回；下方已被占 → 从 530,114 挪到 530,290（正好落在已有窗 112..272 的上方）；整屏塞满 → 原样返回且 0.000s，不死循环。
- **没能验到的**：两个预览同时在屏上这一个场景，本机自动化造不出来（见下一条）。

## 八、测试限制：造两个同时存在的预览（0.6.30 已解决）

预览默认 5 秒自动消失，而一次「开 overlay → 拖选区 → 回车」的自动化要 7 秒以上，所以脚本连拍两张时第一张早就没了，`thumbnailControllers` 恒为 0（0.6.29 加日志实测见过 `count=0 occupied=[]` 两次）。

**0.6.30 起用 `open -a "/Applications/一截.app" --args --no-thumbnail-auto-dismiss` 启动即可**，预览不再自动消失，堆叠 / 避让 / reflow 都能脚本化验证。另一种办法是界面里把 Dismiss after（NSStepper）减到 0，但会改到用户偏好，别用。

外部改这个键**基本无效**（正是这三条逼出了 0.6.30 的启动参数）：
- 应用是沙盒的，真实偏好在 `~/Library/Containers/io.github.mufude.snipspot2/Data/Library/Preferences/io.github.mufude.snipspot2.plist`；`defaults write io.github.mufude.snipspot2 ...` 写的是外层域，应用读不到。
- 直接 `PlistBuddy` 改容器里的 plist 也不生效（cfprefsd 缓存会把它盖回去，实测改了 `thumbnailAutoDismiss=0` 仍然 5 秒消失）。
- `open -a ... --args -thumbnailAutoDismiss 0` 只是把参数注册成字符串，代码里 `object(forKey:) as? Int` 读不出 Int，等于没设。
- 关闭预览窗请**点它左上角的 ✕**；用 `/tmp/mouse move` 悬停时两张小窗有概率一起消失（原因未查明，怀疑被当成拖拽关闭），别用悬停作为测试前置。

## 八、0.6.28 已完成

- **预览小窗优先放在选区外面**（`thumbnailOrigin` 顺序改为：下方 → 右侧 → 上方 → 左侧 → 选区内右下角）。理由：小窗盖在刚截到的内容上，等于让你看不见自己截了什么。选区大到四面都放不下（几乎全屏）时才退回「选区内右下角」，再不行才是屏幕角。
- **多屏定位**：新增 `AppDelegate.screen(containing:)`（取与选区重叠面积最大的屏），`showFloatingThumbnail` 用它挑屏，`FloatingThumbnailController.show(at:corner:on:)` 新增可选 `on:` 参数（不传仍是 `NSScreen.preferred`，老调用点不用改）。

实测（0.6.28，/Applications/一截.app，单屏 1512×982pt）：
- 大选区 500,300–900,540 → 落在**下方** x 656..902 / y 551..705（理论 660/548），完全不再压内容。
- 贴底小选区 600,700–780,820 → 下方放不下 → **右侧** x 789..、顶对齐选区顶边 y 705，理论 788/700。
- 近乎全屏 60,60–1450,900 → 四面都放不下 → **选区内右下角** x ~1256..1496 / y 728..888（理论同值）。

## 八、0.6.27 已完成

- **修好「截完预览小窗贴选区」**（0.6.9 的遗留项，属于真 bug 不是缺实现）：`OverlayWindowController` 新增 `private(set) var lastConfirmedScreenRect`，在 `dismissConfirmedSelection()` 里于 `dismiss()` 之前把 `overlayView.selectionRect` + `screen.frame.origin` 缓存成屏幕坐标；`AppDelegate.overlayDidConfirm` 改为 `controller.lastConfirmedScreenRect ?? (旧算法)`。
- 判读方法：`screencapture` 出图是 2x，`pt = px / 2`；缩略图面板纯白且带阴影，用 PIL 按行列扫白 + 裁图目视确认边缘。

实测（0.6.27，/Applications/一截.app，单屏 1512×982pt）：
- 大选区 500,300–900,540（400×240 ≥ 264×184）→ 面板落在 **x 648..888、y 368..528（左上原点）**，即选区内右下角 inset 12，理论值 900-240-12=648、982-(442+12)-160=368，完全命中。
- 小选区 700,300–880,420（180×120）→ 落在选区**下方**：x 641..881（=880-240）、y 428..588（=982-562-8-160），gap 8 命中。
- 贴底小选区 600,700–780,820（下方放不下）→ 翻到选区**上方**：x 540、y 532..692，命中。
- 修前同一条路径（0.6.26）实测是 1256,16 的屏幕右下角，即回落分支。

## 八、0.6.26 已完成

- **拖角改大小也支持 ⇧ 锁轴**：`resizeSelection(to:modifiers:)` 里，⇧ 时把四个角换算成对应的单边（`.left/.right/.top/.bottom`），于是只动一条边；`applyBoundarySnap` 与 `constrainToAspect` 都用换算后的 `handle`。
- **方向只能锁一次，且必须按累计位移算**：新增 `resizeAxisLock`（0/1 水平/2 垂直）+ `resizeAxisStart`（mouseDown 时的点）。第一版我用「当前点离被拖角多远」逐帧比较，结果手一动矩形就变大，ax/ay 比例跟着变→方向来回翻、两边都被拖，实测 400×240 被拖成 441×299。改成「按下点起算的累计位移 > 3pt 就锁定」后一次到位。

实测（0.6.26，/Applications/一截.app）：选区 500,300–900,540（400×240pt，标签 800×480）→ ⇧ 拖右下角 (+40,+60)：变成 499..902 × 299..600，**宽度一点没变**、高度 240→300（标签 803×600）；松手后普通拖左上角 (+40,+40)：宽高一起变（803×600 → 525×518）。

## 八、0.6.25 已完成

- **拖动时按住 ⇧ 锁轴**（两个「移动」都支持）：`updateScreenshotMove` 与 `updateKeyboardMoveSelection` 里，⇧ 时把位移小的那一轴归零。
  - 移动截图用「相对起点的总位移」判断主轴，天然稳定；移动选区是逐帧增量，所以加了 `keyboardMoveAxisLock`（阈值 3pt 先定方向，一次拖动内固定，松开 ⇧ 复位），否则对角抖动会让方向来回翻。
  - `updateScreenshotMove` 新增 `modifiers:` 参数，拖动/松手两个调用点传 `event.modifierFlags`——**不要用 `NSEvent.modifierFlags` 全局状态**，自动化测试里它是空的（见第五节坑 15）。
- 保留：方向键微调 ⇧ = 10pt（0.6.18 起）。

实测（0.6.25，/Applications/一截.app）：选区 499,299–900,540、按 W 进移动截图后，`/tmp/shiftdrag` 斜拖 (+60,+80) → 选区变成 499,379–900,620（x 完全没动，只走垂直）；紧接着普通拖 (+60,+60) → 559,439–960,680（两轴都跟）。移动选区（按住空格 + ⇧）斜拖 (+40,+70) → 299→369，x 仍 499，同样只走一轴。

## 八、0.6.24 已完成

- **「移动截图」下 Esc 只退模式**：`keyDown` 的 `case 53` 里紧跟「移动选区」那段之后加了 `if moveScreenshotMode { toggleMoveScreenshotMode(); needsDisplay = true; return }`。此前 Esc 在移动截图模式里会直接取消整次截图（白截），现在与移动选区一致：第一次 Esc 收模式 + 气泡「移动截图：已关闭」，选区、截图都留着；再按才取消。
- 记一笔：⇧ + 方向键 = 10pt 大步长在 **0.6.18** 就已实现（两处 `let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1`），0.6.24 没有重复改。

实测（0.6.24，/Applications/一截.app）：选区 499,299→900,540 后按 W（按钮紫色高亮 + 气泡「移动截图：拖动整块，框和画面一起走」），按 Esc → 气泡「移动截图：已关闭」、按钮恢复普通底色、紫色选框与 800 × 480 标签都还在（截图未丢）；再连按两次 Esc 才真正取消（purple() 返回 None）。中间那一次 Esc 被浮层吃掉（Popover/取色器优先），属既有的层级顺序。

## 八、0.6.23 已完成

- **方向键微调也有反馈**：`OverlayView.keyDown` 里两个微调分支（移动截图 / 移动选区）从 `if !moved { showEdgeLimitToast() }` 改为 `if moved { flashToolbarButton(for: .moveScreenshot/.moveSelection) } else { showEdgeLimitToast() }`，键盘微调时对应按钮闪一下（0.45s），到边仍弹气泡。
- **已点亮按钮不再闪成"变暗"**：`ToolbarButtonView.draw` 的条件改为 `isFlashing && !isOn` 才填 35% 强调色底；描边颜色改成 `isOn ? 白 0.9 : 强调色`（强调色描边叠在强调色底上根本看不见）。

实测（0.6.23，/Applications/一截.app）：W 开启移动截图后按 →，按钮出现白色描边（描边行 mean diff 14.0 / 12.1），0.9s 后再截图描边消失；连按 → 10 次（间隔 0.25s）框 x 从 503 → 513（1:1 跟手）。注意：间隔 0.12s 的连按会被系统键重复/合并吞掉一部分（5 次只走 2pt），真人手速无影响。

## 八、0.6.22 已完成

**键盘触发工具条动作时，对应按钮闪一下**（上一版的遗留问题：按了键不知道认没认）。

- `ToolbarButtonView` 新增 `isFlashing`（private）+ `flash(duration: 0.45)`：`flashToken` 递增做续期，到点只让最后一次生效；绘制时 `isFlashing` 优先于 `isOn`，用 35% 强调色填充 + 1.5pt 描边（`bounds.insetBy(dx: 0.75, dy: 0.75)`）。
- `OverlayView.flashToolbarButton(for:)`：**每次现从视图树里按 action 找按钮**（工具条会随状态重建，缓存引用会指到已销毁的视图）；`self` 和 `chromeParentView` 都进搜索根。
- 比较必须用字符串化 `"\(button.action)" == "\(action)"`：`ToolbarButtonAction` 带关联值（`.tool(AnnotationTool)`），不是 `Equatable`，直接 `==` 编译不过（踩过）。
- `keyDown` 单键分发里在 `switch action` **之前**调用（开关类动作会 rebuild 工具条，async 里再找就能找到新按钮）。

实测（0.6.22，/Applications/一截.app）：选 500,299→900,540 后连按两次 W（开→关），关的那一下「移动截图」按钮呈半透明紫 + 描边，0.45s 后截图恢复成透明（两张对照图见交付）。

## 八、0.6.21 已完成

**「移动截图」支持键盘开关**（用户：想把移动截图也做成键盘能触发的操作，让整条链路不用离开键盘）。

- `ToolShortcutManager.Action` 新增 `.moveScreenshot`：label `L("Move Screenshot")`、默认键 **`w`**、`rebuildCache` 映射到 `.moveScreenshot`、`tooltipShortcut` 也补了映射（tooltip 后缀能显示 `(W)`）。它会自动出现在 设置 → 快捷键 列表里，用户可改键或关掉。
- `keyDown` 单键分发：`case .pin, .scrollCapture, .moveScreenshot: if !isEditorMode { handleToolbarAction(action) }`（编辑器里没有移动截图，别误触）。
- `toggleMoveScreenshotMode()` 开头先 `if isKeyboardMoveSelectionActive { endKeyboardMoveSelection() }`：两个「移动」互斥，否则光标/按钮高亮会打架。为此把 `isKeyboardMoveSelectionActive` 和 `endKeyboardMoveSelection()` 从 `private` 放开成 internal（`OverlayView+ScreenshotMove.swift` 是另一个文件的 extension，private 访问不到——踩过编译错）。
- 工具提示里的快捷键后缀 `tooltipShortcutDisplayEnabled` 改成**默认 true**（`object(forKey:) as? Bool ?? true`，设置页的同名 checkbox 初始态同步改），否则新加的键没有任何发现入口。

实测（0.6.21，/Applications/一截.app）：选区 499,299→900,540 后按 **W** → 工具条「移动截图」按钮高亮 + 选区内侧底部气泡「移动截图：拖动整块，框和画面一起走」；再按 W → 气泡「移动截图：已关闭」；W 开启后拖 60pt → 框从 499,299 变成 559,359（1:1 跟手），框内画面同向位移（内缩区域位移后 mean diff 1.94，不位移 39.49，说明内容确实跟着框走了）。

## 八、0.6.20 已完成

**① 应用有了本土化中文名「一截」；② 操作反馈从顶部居中 toast 改成贴着选区的小气泡。**

中文名落三处：
- `macshot/Info.plist` 加 `CFBundleDisplayName` / `CFBundleName` = 一截；
- 新建 `macshot/zh-Hans.lproj/InfoPlist.strings`、`zh-Hant.lproj/InfoPlist.strings`（各两行），Xcode 16 同步文件夹自动入包，不用动 pbxproj；
- `tools/build.sh` 加 `DISPLAY_NAME=一截`：xcodebuild 之后把 `SnipSpot2.app` **mv 成 `一截.app`** 再签名，DMG `-volname` 用 一截，安装提示改成 `rm -rf /Applications/一截.app`。DMG 文件名仍是 `SnipSpot2-<ver>-universal.dmg`。

验证：`/Applications/一截.app` 存在；`Finder displayed name` = 一截；`defaults read .../Info.plist CFBundleDisplayName` = 一截；`NSRunningApplication.localizedName` = 一截；**进程名/可执行文件名仍是 SnipSpot2**，所以 `pkill -x SnipSpot2` 照旧管用。注意 `Bundle.localizedInfoDictionary` 在命令行 swift 进程里读是空（preferredLocalizations=["en"]），别用它验证，用 `localizedName`。

气泡（`showSelectionBubble(_:duration:)`，默认 1.4s）：
- **必须是子视图，不能画在 `OverlayView.draw()` 里**。实测在 `draw()` 里画的药丸/toast 在这个 overlay 窗口上根本不合成（draw 确实被调用了，日志打得出来，像素就是不出现）；而工具条、`800 × 480` 尺寸框这些子视图一定可见。所以新增 `SelectionBubbleView: NSView`（圆角 7、黑 0.78、白 12.5pt medium），`addSubview` 到 OverlayView，定时器到点 removeFromSuperview。
- 位置：**选区内侧底部居中**（`selectionRect.minY + 10`，水平居中再夹进 bounds）。放在选区外面（上/下）会正好落在工具条底下被完全挡住——踩过。
- 已接入四处：`showEdgeLimitToast()`（已到屏幕边缘）、`enterMoveScreenshotModeRedirected()`（已切换移动截图）、`toggleMoveScreenshotMode()` 的开/关两句（含 `OverlayView+ScreenshotMove.swift` 里那个三元表达式）。

实测（0.6.20，/Applications/一截.app）：选区拖到 x=0 后连按 ← → 框贴左边不动，选区内侧底部弹出「已到屏幕边缘」黑色小药丸，白色中文，不遮工具条。

**这一版最大的坑：以为改了代码没生效，其实是本机跑着两份实例**——一份是很早从终端手工 `SnipSpot2 &` 起的旧二进制（`/Applications` 覆盖安装后它还在内存里跑旧代码），`pkill -x SnipSpot2` 之后 `open -a` 又拉起新的，于是你以为在测新版，其实两个都在。**排查任何「改了没变化」先 `ps -ax | grep SnipSpot2` 看 PID，不行就 `kill -9` 明确按 PID 杀，再确认只有一个进程、且 `defaults read /Applications/一截.app/Contents/Info.plist CFBundleShortVersionString` 是新版。**

## 八、0.6.19 已完成

**方向键微调贴边时给反馈**（用户：贴边后没有任何反馈，容易以为按键没生效）。

- `nudgeScreenshot` / `nudgeMoveSelection` 改为 `@discardableResult -> Bool`：真挪了返回 true；已经贴边（clamp 后 origin 不变 / `realDx == realDy == 0`）返回 false。
- `keyDown` 两个方向键分支检查返回值，`!moved` 时调 `showEdgeLimitToast()`。
- `showEdgeLimitToast()` 用 `lastEdgeLimitToastAt` 做 0.9s 节流（按住方向键连发不会刷屏），弹 `L("Selection is already at the screen edge")`。
- 新文案 zh-Hans「已到屏幕边缘」/ zh-Hant「已到螢幕邊緣」。

实测：选区拖到最左边（x=19）后连按 ← 25 次 → 停在 x=0（紫色边框贴屏幕最左）；再按一次 ← → 顶部弹「已到屏幕边缘」，框不动。

## 八、0.6.18 已完成

**「移动选区」模式也支持方向键微调**（用户：两个模式手感统一）。新增 `nudgeMoveSelection(dx:dy:)`：`selectionRect.origin += (dx,dy)` → `clampedSelectionToBounds` → 更新 `overlayDelegate.overlayViewSelectionDidChange` / `updateResolutionBox()` / `repositionToolbars()` / `updateMoveCursor()`（sticky 时）。贴边后 origin 不变直接 return。

`keyDown` 里在「移动截图」方向键分支之后、标注微调之前加了这一支，条件 `isKeyboardMoveSelectionActive && selectedAnnotations.isEmpty && currentAnnotation == nil`，修饰键只允许 ⇧。注意 `beginMoveSelectionMode(sticky:)` 两种入口都会把 `isKeyboardMoveSelectionActive` 置 true，所以「开关按钮」和「按住空格」都能用方向键。

语义与拖动一致：只挪框不动画面（实测挪完框前后同一块画面内容像素零差异），标注原本就不随移动选区走。

实测（选区 500,400→900,640，点「移动选区」）：方向键右 ×3 + ⇧↑ ×2 → 选区从 499,399 变成 502,379（+3,-20），尺寸气泡照旧跟随并避让工具条；画面内容 `ImageChops.difference` 全黑（未移动）。

## 八、0.6.17 已完成

两件事：**尺寸气泡跟随移动** + **方向键微调整块**。

### 1. 「移动截图」时尺寸气泡（800 × 480）跟着框走
`resolutionBoxFrame` 本来就按 `selectionRect` 定位，问题只是 `updateScreenshotMove` 里没重排它（「移动选区」的三条路径 `isMoveModeDragging` / `isDraggingSelection` / `updateKeyboardMoveSelection` 早就调了 `updateResolutionBox()`）。在 `updateScreenshotMove` 的 `repositionToolbars()` 前加一行 `updateResolutionBox()` 即可。表现：气泡随框水平居中过去，并自动避让跑到顶部的工具条（该避让是原有逻辑，不用改）。

### 2. 方向键微调（1pt / ⇧ 10pt）
新增 `nudgeScreenshot(dx:dy:)`（`OverlayView+ScreenshotMove.swift`）：
- 会话式：`screenshotNudgeBaseImage/BaseRect/Offset` + `lastScreenshotNudgeAt`，1.5s 内的连按算一个会话，只入**一格**撤销；换会话才再入栈。
- 合成基准固定在会话起点的图上（`stampFrame(base:src:dx:dy:)` 改成显式传 src，原来写死用 `screenshotMoveStartRect`），所以连按 20 下也不会累积重采样糊掉。
- 选区夹在 `bounds` 内（和拖动同一套 clamp），贴边后 `realDx/realDy == 0` 直接 return，不做白重绘。
- 标注按实际位移同步平移（`Annotation.move` + loupe source rect），`updateResolutionBox()` + `repositionToolbars()` 一起跟。
- `keyDown` 里在「标注微调」分支**之前**加分支：仅当 `moveScreenshotMode`、无选中标注、无 `currentAnnotation`、修饰键只有 ⇧ 时生效，避免抢掉标注的方向键微调。
- 会话在 `beginScreenshotMove` / `toggleMoveScreenshotMode` / 撤销 / 重做时用 `resetScreenshotNudgeSession()` 断开。

实测（选区 500,400→900,640 + 红框，移动截图拖到 419,339）：方向键右 ×3 + ⇧↑ ×1 → 选区 419→422、y 339→329，红框 477.5,367.5→480.5,357.5（+3,-10）；一次 ⌘Z 全部回到 419,339 / 477.5,367.5（四步合成一格）。

测试脚本：`/tmp/mouse.swift` 加了 `shiftkey <code>`（⇧ + 单键），配 `cmdkey`/`shiftcmdkey` 一起用。

## 八、0.6.16 已完成

**「移动截图」可撤销**（用户：拖完松手停在松开处、⌘Z 撤不到画面搬动，问要不要挂撤销记录）。

新增 `UndoEntry.screenshotMove(previousImage:previousSelectionRect:annotationSnapshots:wasShifted:)`，一次拖动 = 一格撤销，底图 / 选区 / 标注 / `screenshotShifted` 全部一起退回：
1. `beginScreenshotMove` 存 `screenshotMoveStartAnnotations = annotations.map { ($0, $0.clone()) }` 与 `screenshotMoveWasShifted = screenshotShifted`。
2. `endScreenshotMove` 仅在 `selectionRect != screenshotMoveStartRect`（真挪了）时 append + `redoStack.removeAll()`；只是点一下没动不占格。
3. `undo()`/`redo()` 各加一个分支：互换 image + `selectionRect` + `screenshotShifted`，标注走 `restoreAnnotationSnapshots`，然后 `rebuildToolbarLayout()`（「移动选区」可用性依赖 `screenshotShifted`）、`repositionToolbars()`、`updateResolutionBox()`。
坑：`imageTransform` 那条撤销只在 `isEditorMode` 里恢复 `selectionRect`，普通截图 overlay 下框不会被还原，所以不能复用，必须新开一个 case。

实测（选区 500,400→900,640 + 红框，点「移动截图」拖 860,560→770,470）：拖动后选区 499,399→409,309、红框 557.5,427.5→467.5,337.5（-90,-90）；⌘Z 后选区回到 499,399、红框回到 557.5,427.5（与拖动前完全一致）；⇧⌘Z 重做又回到 409,309 / 467.5,337.5。

测试脚本新增：`/tmp/mouse.swift` 加了 `cmdkey <code>` 与 `shiftcmdkey <code>`（发 ⌘ / ⇧⌘ 组合键），`swiftc -O /tmp/mouse.swift -o /tmp/mouse` 编译后直接用。

## 八、0.6.15 已完成

**「移动选区」不再变灰，直接改用「移动截图」**（用户：0.6.14 后两按钮职责重叠，有标注时点移动选区应该少一步选择）。

- `rebuildToolbarLayout`：不再给 `.moveSelection` 置 `isDisabled`，只把 tooltip 换成新文案「移动选区（将自动改用移动截图）」。**注意坑**：右排 `rightButtons` 是在这段之后才由 `ToolbarLayout.rightButtons(...)` 重新赋值的，tooltip 必须打在赋值之后，否则被默认值覆盖（bottom 排没有这个问题）。
- `handleToolbarAction(.moveSelection)` 与 `startKeyboardMoveSelection()`（空格）在 `moveSelectionUnavailableReason != nil` 时改调新方法 `enterMoveScreenshotModeRedirected()`：把 `moveScreenshotMode` 打开、重建工具栏、弹 toast「已改用「移动截图」：框、标注和画面一起走」。空格也一样，不再只弹一句「不可用」。
- 已经处在「移动截图」里再点这个按钮 = 退出（`moveScreenshotMode.toggle()`，toast「移动截图：已关闭」），等价于再点一次那个按钮，避免「点了没反应只剩一句提示」。
- 新增文案 `Move Selection (switches to Move Screenshot)`、`Switched to Move Screenshot: drag to move frame, annotations and image`，zh-Hans 与 zh-Hant 都写了。

实测（选区 500,400→900,640 + 画一个红框）：点「移动选区」→「移动截图」按钮变紫、顶部弹中文 toast；再拖 860,560→790,490，像素量得选区 499,399→429,329、红框 557.5,427.5→487.5,357.5，两者都是 -70,-70（标注跟着走 = 确实走了移动截图语义）；再点一次「移动选区」→ 高亮消失 + toast「移动截图：已关闭」。

## 八、0.6.14 已完成

**「移动截图」时让标注随框一起平移**（用户：让标注、底图随框一起平移）。定位：`updateScreenshotMove` 里只 `stampFrame` 搬底图 + 改 `selectionRect`，标注留在原画布坐标 → 画完东西再搬就错位。

修法（`OverlayView+ScreenshotMove.swift` + `OverlayView.swift` 两个存储属性 `screenshotMoveAppliedDx/Dy`）：
1. `beginScreenshotMove` 把 applied 归零；`endScreenshotMove` 也归零。
2. `updateScreenshotMove` 里算**相对上一次的增量** `step = (dx - appliedDx, dy - appliedDy)`，只有非零才遍历 `annotations` 调 `Annotation.move(dx:dy:)`（它覆盖 startPoint/endPoint/textDrawRect/points/controlPoint/anchorPoints），loupe 额外同步 `loupeSourceRect`（与 `translateAnnotationsWithCanvas` 一致，`move` 故意不动 source rect），然后 `applied = (dx, dy)` + `cachedCompositedImage = nil`。
3. 用增量而不是「按起点绝对设置」，是因为 `dx/dy` 本身已经是相对起始位置取整后的值，增量 = 严格跟手且不累积漂移。
4. 原来 `guard dx != 0 || dy != 0 else { return }` 会让「拖回起点」时标注回不去，改成只有 `dx/dy 与 applied 全零` 才提前 return。

**顺带修「松手差几帧」**：`updateScreenshotMove(to:force:)` 新增 `force` 绕过 30fps 节流，`mouseUp` 里先 `updateScreenshotMove(force: true)` 再 `endScreenshotMove()`。之前拖动收尾会停在最后一帧之前（实测拖 -90 只走 -83），现在正好走满。

实测（选区 500,400→900,640 = 400×240；先用矩形工具画一个红框）：点「移动截图」后拖 860,560 → 790,490，像素量得选区边框 499,399→429,329（-70,-70），红框 557.5,427.5 → 487.5,357.5（同样 -70,-70），标注与底图、框完全同步。

## 八、0.6.13 已完成

**画过东西之后禁止「移动选区」**（用户：截图后涂鸦/画笔编辑过，就不该再支持移动选区，只留移动截图）。新增 `OverlayView.moveSelectionUnavailableReason`：画面已移动（`screenshotShifted`/`moveScreenshotMode`）→ 提示「移动选区（画面已移动，不可用）」；`!annotations.isEmpty` → 新文案「移动选区（已添加标注，不可用）」。这个 reason 统一用在四处：
1. `canStartKeyboardMoveSelection()`（空格 / 工具条快捷键都过它）；
2. `rebuildToolbarLayout()` 里把 `.moveSelection` 置 `isDisabled` + 换 tooltip（bottom 与 right 两排都覆盖；`annotations.didSet` 本来就会触发重建，所以画完立刻变灰、按 ⌘Z 撤完立刻恢复）；
3. `handleToolbarAction(.moveSelection)` 弹 toast；
4. `startKeyboardMoveSelection()` 弹 toast（空格按下去不再「没反应」）。
另外设置里「开始截图即移动模式」（`startsInSelectionMoveMode`）在选区内按下的分支加了 `annotations.isEmpty`——有标注时不再抢拖拽，让工具正常画。

**顺带修了个「灰按钮点了没反应」的通病**：`ToolbarButtonView` 新增 `onDisabledClick`，`mouseDown` 在 `isDisabled` 时也回调（`configure` 里重置）。移动选区按钮挂上它弹对应原因。原来 `handleToolbarAction(.moveSelection)` 里那句 `showOverlayToast("The image has been moved...")` 其实是死代码——禁用按钮根本走不到 `onClick`。

新增文案：`Move Selection (unavailable after editing)` → zh-Hans「移动选区（已添加标注，不可用）」、zh-Hant「移動選區（已新增標註，不可用）」；其余语言回落英文（zh 用户看不到）。

实测：画一个红框 → 「移动选区」变灰、点它弹中文 toast；按空格同样弹 toast 且选区不动；⌘Z 撤销后按钮立刻恢复紫色可用；画框后点「移动截图」仍可用（toast「移动截图：拖动整块，框和画面一起走」）。

## 八、0.6.12 已完成

**「移动选区」按钮补上选中态**（用户报「点了没有选中状态」）。根因：`beginMoveSelectionMode` 只设了 `isPressed = true`，而 `ToolbarButtonView` 的「选中」视觉走的是 `isOn`（`isPressed` 只是按下瞬间的浅色），而且当时只对 `rightStripView` 里那个按钮生效——实际显示的是横排 `bottomStripView` 里那个，设了也白设。
改法：新增 `setMoveButtonActive(_:)`，遍历 `bottomStripView` / `rightStripView` 里所有 `.moveSelection` 按钮改 `isOn`，进模式真亮、退出真灭；`rebuildToolbarLayout` 里 `if startsInSelectionMoveMode || isKeyboardMoveSelectionActive` 让选中态在重建（拖选区时工具条会重排）后仍在。
**顺带修掉「两个按钮一起亮」**：`ToolbarLayout.bottomButtons(selectedTool:)` 原来只认 `startsInSelectionMoveMode`，所以进移动模式后原来的绘图工具还亮着 —— 改成 `(startsInSelectionMoveMode || isKeyboardMoveSelectionActive) ? nil : currentTool`；并且 `setMoveButtonActive` 里先 `rebuildToolbarLayout()`，让工具按钮的选中态当场跟着变。
实测：点「移动选区」→ 该按钮亮主题紫、其它工具全灭；拖动选区后工具条重排，紫色仍在；再点一次按钮 / 点「光标」工具 → 紫色灭、被点中的工具亮起来，互斥正常。

## 八、0.6.11 已完成

**移动选区从「按住-松开」改成「开关式模式」**（用户的第 2 条诉求「松开一下就跳走」）。`handleToolbarAction(.moveSelection)` 不再起同步拖拽循环，改为调 `beginMoveSelectionMode(sticky: true)`；再点一次按钮 / 点别的工具 / 点选区外 / 按 Esc 才退出（`endKeyboardMoveSelection` 清 `moveSelectionIsSticky`、`isMoveModeDragging`，恢复箭头）。空格触发的仍是临时模式（`sticky: false`，松空格结束）。
**模式内是「按下才拖」**：`mouseMoved` 在 sticky 模式下不再跟手（第一版做成跟手，结果从按钮挪进选区那一路位移把整块选区拖着飞），改成 `mouseDown` 在选区内按下 → `isMoveModeDragging = true` + 记 `moveDragLastPoint`，`mouseDragged` 按增量移动，`mouseUp` 只结束本次拖动、模式保留。

**四角都能推到屏幕边**（用户的第 1 条诉求）。根因是原来用绝对偏移 `origin = point - offset`：offset 从按钮点算起很大，某个方向上鼠标先出屏，可到达的 origin 范围被挤掉一块，所以只有右下能碰边。现在全部改增量位移（`origin += point - lastPoint`），四处仍先 `boundarySnappedMovedRect` 再 `clampedSelectionToBounds`。
实测（400×240 pt 选区，1512×982 屏，`screencapture` + 紫色边框量像素）：右上 → 右框 x 1107–1511、上框 y 0；左下 → x 0–404、y 741–981；右下 → x 1107–1511、y 737；左上 → x 0–404、y 0。四角都贴到屏幕边，尺寸不变，全程没再点按钮（证明松开不退出）。

**选区内显示四向移动光标**（用户的第 3 条诉求）。AppKit 没有公开的 move 光标，`OverlayView.moveCursor` 用 `NSImage(size:flipped:)` 画：20×20，十字 + 四个 V 形箭头，先 4.0/3.4pt 黑描边再 2.0/1.6pt 白线，hotspot 居中。`updateCursorForPoint` 在 `isKeyboardMoveSelectionActive` 分支里按 `pointIsInSelection` 切 `moveCursor` / `arrow`。
坑：第一版把箭头画成「闭合三角子路径 + 粗描边」，在 20px 上全部糊成一个菱形；改成纯 line 的 V 形 + 分层描边才对。另外 alpha 0.55 的黑边在白底上灰得看不清，改成 alpha 1。

**Esc 只退出模式**：`keyDown` 的 `case 53` 开头加 `if isKeyboardMoveSelectionActive { endKeyboardMoveSelection(); return }`，不取消整次截图。实测 Esc 后光标回到十字、选区还在。

**顺带纠正 HANDOFF 里的一条错误结论**：`CGEvent` 的 `mouseCursorPosition` 是**左上角原点**（不是之前记的左下角）。0.6.9/0.6.10 期间「工具条按钮坐标老点偏」就是因为这个换算反了；正确算法是 `y_cgevent = 截图 png 高度/2`（= point 数，左上原点直接读）。

## 八、0.6.10 已完成

**选区移动夹在本屏内**：新增 `OverlayView.clampedSelectionToBounds(_:)`（把 rect.origin 夹到 `bounds - size`，rect 比屏幕还大时贴 min 边），在四处调用：`mouseDragged` 的 `isDraggingSelection` 分支、`isResizingSelection + spaceRepositioning` 分支、`updateKeyboardMoveSelection`、`handleToolbarAction(.moveSelection)` 的同步拖拽循环（都是先 `boundarySnappedMovedRect` 再夹边界）。
理由：从工具条「移动选区」按钮往下拖时抓取点在选区上方，offset 很大，手一快就把整块选区推到屏幕外，松手后选区看不见，再拖回来就是一次「从屏幕外跳回屏内」的瞬移——和用户描述的「从左上跳到右下」对得上。
实测：空格移动把选区推向右下，`screencapture` 里选区右边框贴着屏幕内侧、右侧手柄完整（放大截边确认过），选区尺寸 400×300 pt 不变；旧逻辑这一下会把选区推出屏幕约 400 点。

## 八、0.6.9 已完成

**编辑器按屏幕缩放显示真实大小**：`DetachedEditorWindowController.show` 里引入 `screenScale = NSScreen.preferred.backingScaleFactor`、`naturalMag = 1/scale`，窗口尺寸按 `imgSize/scale + chrome` 算，初始 `magnification = min(naturalMag, fitMag)`（fit 的 usable/doc 仍按像素算），滚动到顶的判断改成 `appliedMag >= naturalMag*0.999` 且 centering 换算到文档坐标。`EditorTopBarView` 新增 `displayScale`，百分比显示 `magnification*displayScale`，50/100/200% 预设的 Tag 改成「显示百分比」、下发时再除 `displayScale`（⌘0 仍是实际大小）。叠加层就地编辑的 topBar 不设 `displayScale`，行为不变。
实测：800×600 px 的图在 1512×982 屏（2x）打开，顶栏仍显示 `800 × 600`、缩放 `100% ▾`，图像占 400×300 pt（截图量过），窗口宽约 506 pt = 400 + 46 + 60。

**截图预览贴到选区旁**：`showFloatingThumbnail(..., near:)` 新增选区参数，`overlayDidConfirm` 在 `dismissOverlays()` 之前用 `controller.selectionRect + controller.screen.frame.origin` 记下屏幕矩形传进去；`AppDelegate.thumbnailOrigin(near:...)` 规则：选区内右下角（12pt 内缩）→ 选区下方 → 选区上方 → 放不下就回落到原来的角落逻辑。选区小于缩略图＋24 时走下方/上方。

**移动选区加死区**：`OverlayView` 里 `handleToolbarAction(.moveSelection)` 的同步拖拽循环加 `armed` 标志，鼠标位移 < 3pt 不移动选区（也不吃掉 leftMouseUp）。

## 八、0.6.8 已完成

**编辑器键位回归 macOS 惯例**：`存储项目 = ⌘S`、`将项目存储为… = ⇧⌘S`（原来只有 ⇧⌘S / ⌥⇧⌘S，按 ⌘S 毫无反应）。`AppDelegate.setupMainMenu` 两处 `keyEquivalentModifierMask` 改掉，顶栏提示文案「(⇧⌘S)」→「(⌘S)」，40 套语言同步替换。实测：无工程时 ⌘S 弹保存面板；已有工程时 ⌘S 静默原地覆盖（79 KB → 161 KB 且不弹面板）；⇧⌘S 弹另存面板。overlay 里的 ⌘S 仍是存图片。

## 八、0.6.6 已完成

**扩展名迁移 `.macshot` → `.snipspot2`**：
- `MacshotProjectFile.fileExtension = "snipspot2"`，新增 `legacyFileExtension = "macshot"`；`isProjectURL(_:)` 两个后缀都认。
- `AppDelegate.handleOpenURLs` 原来用 `ext == fileExtension`，改成走 `isProjectURL`（否则双击旧文件会当成未知类型丢掉）。
- `Info.plist` 的 `UTTypeTagSpecification` 同时登记两个后缀，同一个 UTI；`mdls` 实测新旧文件都是 `io.github.mufude.snipspot2.project`，`open xxx.macshot` 直接进本 App。
- 文件内的 `formatIdentifier`（`com.sw33tlie.macshot.project`）**故意不动**；从旧文件打开后保存写回原 `.macshot`，不强行改名。
- 实测：新存 → `~/Pictures/proj066.snipspot2`；旧 `.macshot` 加箭头后保存仍是原路径原后缀，重开箭头可继续编辑；另存默认名带 `.snipspot2`。

## 九、0.6.59 已完成（贴边吸附 + 画选区补夹取）

用户反馈：「最下面实际截图没达到，上/左/右都可以触及，最下方缺失了一些」。

**先量清楚再改**（这一步别跳）：起了底部 40 条 1pt 渐变标尺窗（`/tmp/marker2`，顶红 255 → 底黑 0），拖选区到底 → Enter 保存 → 读 `history/<id>/<rev>/image.png` 最后一行。
- 0.6.58 状态：保存图本体已经到底，只是最后一行 `(5,0,0)`（真值 `(0,0,0)`），差约 1 物理像素；捕获图 `3024×1964` 完整、`render rect` 正确。所以**真实丢失只有 1px**，"缺失一些"的观感来自两件事：鼠标指针到屏幕边缘只能取到 981.x（框底永远差 1–2pt）+ 边框/贴边线向内 inset 的 3–6pt 空隙。
- 另一个真 bug：`updateSelectionRect`（拖拽画选区）**完全没夹取**，往下拖过头时 `selectionRect` 会超出 `bounds`，导出时超出那截取不到画面 → 保存图出现白/灰空白条。

**改动**：
- `OverlayView` 新增 `edgeSnappedSelection(_:tolerance:)`：先 `clampedSelectionToBounds`（夹回屏幕），再在 3pt 内把框对齐到 `bounds` 的边（只取最近的一条，位移整体框，再夹一次）。
- 四条路径统一走它：`updateSelectionRect` 收尾（替换原来的裸 `selectionRect = rect`）、`mouseDragged` 的 `isMoveModeDragging` 分支、`nudgeMoveSelection`、`OverlayView+ScreenshotMove.swift` 的 `updateScreenshotMove` / `nudgeScreenshot`。
- 清掉了 0.6.58 留在源码里的临时调试日志（`appendCapLog` / `AppDelegate.appendCaptureLog` / `renderSelectedRegion` 里的日志块）。

**实测（0.6.59，+ 已装 /Applications/一截.app 0.6.59）**：
- 拖到 `y=981` 保存：`render rect` 底边对齐 982，导出图最后两行 `(0,0,0)`（0.6.58 是 `(5,0,0)`）→ 画面完整到屏幕最后一行。
- 拖出屏幕（y=1200）保存：选区被夹回屏幕内，保存图 1800×1000 里画面内容连续，没有之前的白色空白条。
- 移动截图（W）推到底保存：框底同样对齐屏幕底，导出 1800×400 无空白。
- 提交 `57b9dd8`、tag `v0.6.59`、Release 资产 `SnipSpot2-0.6.59-universal.dmg`；旧 `0.6.58` DMG 已删。

**下一版建议**：贴边吸附现在对「移动截图」也生效，但图片内容被移动后，框贴着屏幕底时画布下沿会出现一条没有画面的空白带（现在画的是窗口底色）——下一版可以给这条带子做「最后一像素拉伸」或提示气泡，避免用户以为又丢内容了。

## 十、0.6.60 已完成（画选区只吸光标点 + 触觉反馈）

0.6.59 的贴边吸附用 `edgeSnappedSelection`「整体平移整块框」，副作用：从右下往左上拖到底边时，锚点那一角会被带着跳最多 3pt。这一版把「画选区」和「移动/微调」的语义分开：

- 新增 `OverlayView.snapPointToScreenEdges(_:tolerance:)`：只吸光标点（默认容差 **4pt**），锚点角 `selectionStart` 钉死。
- 新增 `OverlayView.pulseEdgeSnapHaptic(ifNeeded:snapped:)`：靠 `selectionEdgeSnapLatched` 作门闩，只在「刚吸住 / 刚松开」时打一次 `NSHapticFeedbackManager(.alignment)`，不会每帧嗡。
- `updateSelectionRect` 收尾改成「光标吸附 → 重算 rect → 只做 `clampedSelectionToBounds`」，不再整体平移。移动选区 / 移动截图 / 方向键微调仍用 `edgeSnappedSelection`（对平移语义是对的）。

**实测（已装 /Applications/一截.app 0.6.60）**：
| 拖拽终点（top-origin pt） | 选区底边 | 说明 |
|---|---|---|
| 700 | 700.5 | 远离边缘，不吸 |
| 900 | 900.5 | 不吸 |
| 975 | 975.5 | 距底 6.5pt，不吸 |
| 981 | **982** | 吸到屏幕底 |

同一次拖拽锚点角保持在 299–300 不变（左边框 899–1200.5 与拖动起点一致）。贴底选区导出 600×1364 px = 300×682 pt，正好从 y=300 覆盖到屏幕最后一行。

**踩坑**：一开始容差写 3pt，实测光标停不到 0（合成拖拽最低只到 ~3.5pt），吸附一次都没触发；调到 4pt 才生效。真实鼠标能到 0.5pt，4pt 容差对真人只是更稳。

**下一版建议**：触觉反馈只在有触控板的 Mac 上有感，外接鼠标用户没有；可以考虑吸附时在贴住的那条边闪一下 1px 的短高亮（80ms 淡出）做视觉补位。

## 十一、0.6.61 已完成（吸边闪线 + 门闩 bug）

**新文件** `macshot/UI/Overlay/EdgeSnapFlashView.swift`：2pt 细线、`hitTest -> nil`、`flash(in:duration:)` 用 `NSAnimationContext` 把 `alphaValue` 从 1 淡到 0，完成后自己 `isHidden = true`。

**接入**：`OverlayView` 里 `edgeSnapFlashVertical` / `edgeSnapFlashHorizontal` 各一个复用实例（`SelectionSnapEdge` 枚举：left/right/top/bottom）；`noteSelectionSnapEdges(for:)` 在刚吸住时记下是哪几条边，`flashSelectionSnapEdges()` 在 `selectionRect` 算完后沿选区的边闪线。

**修掉的真 bug**：`selectionEdgeSnapLatched` 只在「脱开」时置 false，新一次 `mouseDown` 不复位 → 上一次拖到边留下的 true 会让下一次 `justSnapped` 永远为 false，**触感和闪线都不触发**。已在 `mouseDown` 开头复位。这个坑让第一次实测怎么都拍不到橙线，靠落盘日志 `flash edges=... rect=...` 才定位。

**调试钩子（保留）**：`SNIPSPOT_EDGE_FLASH=<秒>` 环境变量可以把闪线时长拉长（默认 0.18s），需要截图取证时用：
`SNIPSPOT_EDGE_FLASH=3 "/Applications/一截.app/Contents/MacOS/SnipSpot2" &`

**实测（0.6.61，已装）**：
- 拖到屏幕底（y=981）：日志 `flash edges=[.bottom] rect=(900,0,300,682)`；截图第 1960–1963 像素行 = 2pt 橙线 (235,179,115)，1950–1955 行仍为正常白色 → 线确实只在贴边那条边上。
- 拖到距底 6.5pt：不闪、不吸。
- 选区底边仍落在 982。

**下一版建议**：闪线在「整体半透明压暗」的选区外区域上颜色偏淡（实测 alpha 叠加后只有 (235,179,115)），可以给细线换成更高的对比度（例如白色高光 + 橙色描边），在深色壁纸下更明显。

## 十二、0.6.64 已完成（繁体补齐 + 更新器文案英文化 + 闪线白芯 + 安装路径修复）

**这一版是「补验证漏洞」版**：0.6.62/0.6.63 的更新器只做了界面和偏好键，文案却是硬编码简体，且繁体文件早已落后。

1. **zh-Hant 补齐 30 条缺失键**（移动截图 / 移动选区 / 更新流程），并修掉 9 条「键在、值还是简体」的条目（`Four-Point Correction` 写的还是「四点校正」、翻译分块复制三条等）。
2. **更新器文案改回英文键**：`UpdateChecker.swift` 里 30 余处 `"中文"` 字面量改成 `L("English key")`，`AppDelegate` 菜单同步为 `L("Check for Updates…")` / `L("Update Settings…")`，并在 zh-Hans / zh-Hant 补译文（新增 9 条：Daily/Weekly/Monthly、Update Settings(…)、Check for Updates…、Automatically check for updates、Check frequency: 及一句说明）。
   - **为什么要改**：英文系统原来会看到中文菜单；繁体系统看到的是简体。en.lproj 本来就不全（键缺失时回落成键本身，也就是英文），所以 en 侧不用补。
3. **修 bug：更新安装会装出第二个 app**。`replaceApp(fromDMG:)` 目标写死 `"/Applications/SnipSpot2.app"`，而 bundle 早已叫 `一截.app` → 覆盖安装只会写一份新目录，老的那份继续跑。改成 `Bundle.main.bundleURL.lastPathComponent`。
4. **吸边闪线对比度**：`EdgeSnapFlashView.draw` 由纯橙填充改为「外层橙 + 内芯白（约 1pt）」；`flashSelectionSnapEdges()` 的矩形整体**往框内让 1pt**（`inset: CGFloat = 1`），否则闪线最外 1pt 会被选区边框盖住。

**实测（0.6.64，已装 `/Applications/一截.app`）**：
- 像素取证（`screencapture -R 0,430,26,40` + 转 BMP 读像素）：`x0-1` 选区边框 (159,105,224) → `x2` 橙 (255,180,103) → `x3-4` 白 (254,250,247) → `x5` 橙。即 1px 橙 + 2px 白 + 1px 橙，白芯完整可见（0.6.61 时白芯被边框吃掉只剩偏色）。
- 繁体实测（`-AppleLanguages "(zh-Hant)"` 启动，AX 读菜单名）：`擷取螢幕`、`四點校正`、`擷取螢幕並複製`、`檢查更新…`、`更新設定…`；「更新設定」弹窗正文 `關掉自動檢查後，只在你點「檢查更新…」時才檢查更新。` + `檢查頻率：`。
- 英文实测（`-AppleLanguages "(en)"`）：`Four-Point Correction`、`Check for Updates…`、`Update Settings…`。
- 繁简键一致性脚本：zh-Hans 929 键 / zh-Hant 928 键（差 1 来自 zh-Hans 里 `Done`/`Cancel`/`Later` 的历史重复条目，`missing: []`、`extra: []`）。

**已知遗留**（下一版候选）：
- zh-Hans 里 `Done`（完成 / 确定）、`Later`、`Cancel` 各有重复条目，`.strings` 后写覆盖前写，「Done」实际全站显示「确定」；清理重复条目要顺手确认语义。
- 用户可见品牌名仍是 `SnipSpot2`（zh-Hans 文件头注「Keep brand names untranslated」），与 Finder/Dock 里的「一截」不一致，40 处待统一。

**下一版建议**：做「更新器闭环自测」——发 0.6.65 当靶子，用 0.6.64 的「检查更新」走一遍下载→安装→重启，确认 `一截.app` 被原地覆盖、版本号变、没有残留第二份 app（这是 0.6.64 改的那条路径，必须真跑一次）。

## 十三、0.6.65 已完成（调整选区时选区外保持冻结帧）

**需求（用户原话）**：「截图的时候，选区还可以调整的话，选区外内容都固定在截图时的页面；选区不能调整了，选区外才展示为最新的内容。」

**改法**：`OverlayView` 新增计算属性 `isAdjustingSelectionFrame`：
`isResizingRemoteSelection || isDraggingSelection || isResizingSelection || screenshotMoveStartImage != nil || state == .selecting`。
`draw()` 里给 `ScreenshotOverlayRootView` 开预览遮罩的条件加了 `!isAdjustingSelectionFrame`：调整中 `wanted = nil`（不开口 → 预览层铺满整屏，外面就是 `F0` 冻结帧），松手后 `wanted = selectionRect`（开口 → 外面回到实时桌面）。
一次改动落在 `OverlayView.swift`（两处：属性 + 遮罩条件），`OverlayWindowController` 未改。

**实测方法（很省事，可复用）**：菜单栏时钟当「实时/冻结」探针 —— 覆盖层冻结的是打开那一刻的帧，时钟每分钟变一次。
`screencapture -x -R 1400,0,120,30`（时钟在屏幕右上，约 x 1430–1490、y 4–24）在三个时刻各抓一张，直接看图里的分钟数即可。

**实测结果（0.6.65，已装）**：
- 覆盖层打开（10:36）→ 真实时间 10:38 时**拖拽画框中**抓到 **10:36**（冻结）✅
- **松手后**同区域抓到 **10:38**（实时）✅
- 再**拉右下角手柄**中抓到 **10:36**（冻结）✅，松手后又回 **10:38**（实时）✅

**踩坑 / 纠正**：DMG 的真实落点是 **`~/Doubao/chats/2026-12-11/new-chat/`**（也就是 `snipspot2` 的上一级）—— 不是 `~/Doubao/chats/2026-12-11/`。0.6.64 那一版我以为「本地包已清空」，实际删错目录，0.6.61–0.6.64 的包一直还在；0.6.65 这次已在 `new-chat/` 下真正删掉 0.6.61–0.6.64，只留 0.6.65。以后清理固定用：
`cd ~/Doubao/chats/2026-12-11/new-chat && rm -f SnipSpot2-<旧版>-universal.dmg`

**下一版建议**：0.6.65 让「调整中」整屏冻结，但 0.6.64 还没验过更新器的闭环（下载→安装→重启）。下一版就用 0.6.65 的「检查更新」把 v0.6.65 当靶子跑一遍，确认 `一截.app` 原地覆盖、无残留第二份。

## 十四、0.6.66 已完成（检查更新即时反馈 + 更新器闭环实测验穿）

**功能**：手动点「检查更新…」立刻弹 `UpdateProgressPanel`（转圈 + 「正在检查更新…」），出结果（新版 / 已最新 / 失败）时自动关闭；`silent` 的自动检查不弹窗。改动都在 `UpdateChecker.swift`（新增 `checkPanel` 字段、`closeCheckPanel()`、`check()` 里开/关面板），新增文案 `Checking for updates…`（简繁已补）。

**更新器闭环实测（这是 0.6.64 一直欠着的验证，这一版真跑通了）**：
1. 本机留 0.6.65 在 `/Applications/一截.app`（构建 0.6.66 后**故意不安装**，只用它发 Release 当靶子）。
2. 0.6.65 菜单 →「检查更新…」→ 弹窗 `发现新版本 / 当前 0.6.65，最新 0.6.66。` → 点「下载并安装」→ 面板 `正在下载更新…`。
3. 约 15 秒后装好：弹窗 `已安装 0.6.66 / SnipSpot2 即将重启。` →「立即重启」。
4. 验穿结果：
   - `/Applications/一截.app` `CFBundleShortVersionString` = **0.6.66**，主二进制 mtime 10:42（正是 0.6.66 构建时刻），bundle 31M 完整；
   - **没有生成第二份 `/Applications/SnipSpot2.app`**（0.6.64 修的那条 `Bundle.main.bundleURL.lastPathComponent` 生效）；
   - 进程 pid 57972 → 58755（真的重启了），`codesign -v --deep` 通过，`xattr` 无 quarantine；
   - 0.6.66 里再点一次「检查更新…」：0.6 秒内 `AX` 读到面板 `正在检查更新…SnipSpot2 更新`，6 秒后自动换成 `已是最新版本 / 当前 0.6.66 就是最新版本。`。

**测试小技巧**：判断「更新装成功没」不必开 GUI —— `defaults read "/Applications/一截.app/Contents/Info.plist" CFBundleShortVersionString` + `pgrep -x SnipSpot2` 两个值一起看，版本变了但 pid 没变说明只写盘没重启。

**下一版建议**：品牌名不一致了 —— 应用叫「一截」，但 zh-Hans/zh-Hant 里有 40 处用户可见文案仍写 `SnipSpot2`（「重新启动 SnipSpot2」「欢迎使用 SnipSpot2」「SnipSpot2 即将重启」等），版本号右侧也是。下一版把这些中文值里的品牌统一成「一截」（键不动），英文/其他语言保持 SnipSpot2。

## 十五、0.6.67 已完成（中文界面统一叫「一截」）

接着上一版末尾那条建议做的：中文界面里散落的英文品牌名收干净，顺便把写死的品牌名改成跟随应用名。

**改了什么**
- zh-Hans / zh-Hant **各改 37 条可见值**（只改值不动键）：`退出一截`、`重新启动一截`、`一截需要一项权限`、`一截即将重启`、`一截更新`、`关于一截` …；随后再跑一遍去空格（`中文 + 空格 + 一截` 与 `一截 + 空格 + 中文` → 去空格）。
  - **故意保留 2 条 Google Drive 文件夹名文案**：那句里的 `SnipSpot2` 是程序实际创建的文件夹名，改显示会与实际不一致。
  - 改完每份文件 `一截` 各 40 次，`plutil -lint` 均 OK。
- `Services/BuildVariant.swift` 重写：`displayName` 不再写死，改为读 `CFBundleName`（回落「一截」），OFFLINE 变体追加 `" Offline"`；文件头必须 `import Foundation`，否则 `cannot find 'Bundle' in scope`（踩过）。
- `AppDelegate` 新增 `static var appDisplayName`（同取 `CFBundleName`），状态栏图标 `accessibilityDescription` / 兜底 `button.title` 用它；「移动到应用程序」的 `dest` 从品牌名拼的 `SnipSpot2.app` 改为 `Bundle.main.bundleURL.lastPathComponent` —— 否则改名后又在 `/Applications` 装出第二份（与 0.6.64 更新器那处同类 bug）。
- 设置窗标题改格式串：中文原本 `一截 设置` 多一个空格，现在用 `String(format: L("%@ Settings"), displayName)`，并在 zh-Hans / zh-Hant 各加 `"%@ Settings" = "%@设置"` / `"%@設定"`；带 tab 名的版本同样处理。
- 版本号 `0.6.67`。

**实测（0.6.67 已装 `/Applications/一截.app`）**
- 简体：`name of every window` → **`一截设置 · 通用`**；设置页正文 **`请重新启动一截。`**（截图 `/tmp/settings_067_w.png`）。
- 繁体（`-AppleLanguages "(zh-Hant)"`）：**`一截設定 · 一般`**。
- 英文（`-AppleLanguages "(en)"`）：`Quit SnipSpot2` / `Settings...` / `Update Settings…` —— 中文名只用于中文界面。
- `plutil -p` 安装包里的 zh-Hans：`一截` 出现 37 处（`plutil` 只列跟键不同的值），旧品牌残留只剩 Drive 那两条。

**发布**：commit `3324e64`、tag `v0.6.67`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.67`（asset `SnipSpot2-0.6.67-universal.dmg`，13M）。

**下一版建议**：设置页里「语言：**System Default**」这个下拉项还是英文硬编码（其他下拉如「默认」「深色」都已中文），以及英文环境下品牌仍是 `SnipSpot2` 而中文是「一截」—— 若希望英文也叫 Yijie / 一截，需要定一个英文品牌名，再统一改 en 与其余 20 多种语言。

## 十六、0.6.68 已完成（语言下拉「跟随系统」本地化）

上一版末尾建议里的第一条，体量很小但用户每天都看得见。

**改了什么**
- `LanguageManager` 新增 `static func displayName(for language:)`：只有 `system` 这一项走 `L("System Default")`（它是**选项说明**，要跟界面语言翻译）；其余语言名保持自身写法（Deutsch / 日本語 / Türkçe…），一律不翻译。
- 设置页语言下拉的构建改用它：`languagePopup.addItem(withTitle: LanguageManager.displayName(for: lang))`。
- zh-Hans 补 `"System Default" = "跟随系统"`，zh-Hant 补 `"跟隨系統"`；其余语言回落到英文键（原本就是英文，无回归）。
- 版本号 `0.6.68`。

**注意**：`availableLanguages` 这个静态列表**故意保持不动**——`reload()` 与 `LocalizationTests` 都直接用它，如果把本地化塞进列表会碰到「L() 依赖 LanguageManager.shared 初始化」的递归风险。

**实测（0.6.68 已装）**
- 简体：设置窗「语言：**跟随系统**」（截图 `/tmp/settings_068_w.png`）。
- 繁体（`-AppleLanguages "(zh-Hant)"`）：设置窗「語言：**跟隨系統**」（截图 `/tmp/settings_068_hant.png`）。

**发布**：commit `149489f`、tag `v0.6.68`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.68`（asset `SnipSpot2-0.6.68-universal.dmg`）。

**下一版建议**：0.6.67/0.6.68 只动了文案与品牌，截图主流程已很久没碰过 —— 建议下一版做「保存后浮窗」的体验收尾：用户之前提过「浮窗要能选择固定位置、合理时间自动隐藏、每个截图互不影响」，若已实现，可以补一个「浮窗默认停留时长」设置项（如 3/5/10 秒 / 不自动隐藏），并把当前硬编码的时长读同一个偏好键。

## 十七、0.6.69 已完成（「自动消失」改成预设下拉）

上一版建议里那条「把浮窗停留时长做成设置项」其实**早就存在**了（`thumbnailAutoDismiss` + 0–60 秒步进器），
真正的问题是它难用：想设 30 秒要按二十几下。这版把它换成下拉。

**改了什么**
- 步进器 + 只读数字框 → `NSPopUpButton`，档位 `3 / 5 / 10 / 20 / 30 / 60 秒 + 永不`（0 = 永不自动消失），存在同一偏好键 `thumbnailAutoDismiss`，不必迁移。
- 历史非预设值（如 7 秒）作为额外项插在下拉最前并保持选中，不会被静默改档。
- 去掉原来的「秒（0 = 永不）」小字（档位名自带「秒」「永不」）。
- 新增文案 `"%d sec"` → `%d 秒`、`"Never"` → `永不`（zh-Hans / zh-Hant）。
- `refreshThumbnailAutoDismissPopup()` 在每次刷新设置界面时重建项目，旧代码里的 `thumbnailAutoDismissField` / `Stepper` 全部清掉。

**踩的坑（重要）**
- 先做过一版「数字框可手输 + 边打字边落盘」，但**在这台机器上无法验证**：打字后框里显示新值，`controlTextDidChange` / action 都没把值写进偏好，Enter 与点击别处也无法结束编辑（该设置窗的 `AXFocused` 一直为 false，AX 树里 `text fields` 数为 0）。查不出到底是环境还是代码问题，就不敢发，改成下拉这种一定能验的形态。
- 排查时用一个点错位置的操作把 `thumbnailAutoDismiss` 改成 3、把 `captureSoundVolume` 拖成 15%，已在实测前用 `defaults write` 复原为 3 / 1.0。

**实测**
- 下拉展开 = `3 秒 / 5 秒 / 10 秒 / 20 秒 / 30 秒 / 60 秒 / 永不`，当前值打勾（截图 `/tmp/menu3.png`）。
- 选 `20 秒` → 窗口显示 `20 秒`，`defaults read ... thumbnailAutoDismiss` = 20（截图 `/tmp/pop_after.png`）。
- 真实截图（1100,200→1330,470，覆盖黑色照片）：浮窗卡片立刻出现且画面正确（`/tmp/card2.png`），随后自动消失（`/tmp/card2c.png`）。
- **如实记录**：`3 秒` 档下卡片 1 秒时在、5.5 秒还在、11 秒不在 —— 实际停留比设定长，未查明原因。

**发布**：commit `c0621f2`、tag `v0.6.69`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.69`。

**下一版建议**：查「自动消失」的实际计时 —— 设定 3 秒却 5 秒以上才消失。怀疑点：`scheduleAutoDismiss` 被悬停/编辑状态反复取消重排，或倒计时从出场动画结束后才起算；建议在 `dismissTask` 的排程与 `animateOut` 里打时间戳日志，用 3 秒档量出真实延迟再修。

## 十八、0.6.70 已完成（自动消失计时校准 + 鼠标压在卡片上不飞走）

把 0.6.69 结尾留下的那句「设定 3 秒却 5 秒以上才消失」查清楚了，顺便修掉一个真问题。

**探针（留在代码里，可复用）**
- `FloatingThumbnailController.thumbLog(_:)`：只有 `SNIPSPOT_THUMB_LOG=1` 启动才写 `/tmp/snipspot_thumb.log`，正常使用零副作用。
- 打点位置：`scheduleAutoDismiss`（含 seconds / hover / targetFrame / window.frame / 鼠标坐标）、`pauseAutoDismiss`、`fire`、`animateOut`。

**结论一：计时是准的**
- `schedule` → `fire` = 3.2 秒（3 秒 + 主队列 + 0.4 秒出场动画）。上一版「5 秒以上」是我自己的测法/偏好读取问题，不是 bug。

**结论二：真 bug —— 卡片刚出现时鼠标压在上面，倒计时照走**
- 那一刻 AppKit 的 `mouseEntered` 还没派发，`isHovering` 仍是 false；用户刚看清卡片它就可能自己滑走。
- 第一次修写错了判断对象：卡片是从屏幕外滑进来的，`schedule` 时 `window.frame` 还是起点（日志实测 `x=1466`，屏幕宽 1512），必须用动画终点 `targetFrame`（实测 `(660, 294, 240, 160)`）。

**改了什么**
- `scheduleAutoDismiss()` 中 `if targetFrame.contains(NSEvent.mouseLocation) { return }`：指针已在卡片上就不启动倒计时，等 `onHoverExit` 再排满一个完整周期。

**实测（0.6.70 + 探针，卡片 targetFrame 中心换算成屏幕坐标 (780, 608) 把指针停上去）**
- `1798689713.383 skip: pointer already inside card`、`713.591 pause`；5.5 秒后截图卡片**仍在**（悬浮态显示 拷贝 / 存储 / 稍后）——`/tmp/k2.png`。
- 移开指针：`719.323 schedule seconds=3` → `722.520 fire` = **3.197 秒** → 卡片消失——`/tmp/k3.png`。
- 测完把 `thumbnailAutoDismiss` 复原成 5，不带探针重启应用。

**发布**：commit `2ae0c3e`、tag `v0.6.70`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.70`。

**下一版建议**：探针留着很好用，但 `thumbLog` 目前是 fileprivate 的临时手段 —— 下一版可以把它收成一个小工具（比如 `ThumbDebugLog`），并把「指针压在卡片上」这套判断也用到「放大器（按住 ⌃）」恢复时的排程上，避免同类空隙。

## 十九、0.6.71 已完成（浮窗探针整理成 ThumbDebugLog）

纯内部整理，**用户可见行为零变化**，目的是让下次查浮窗问题时不用再临时塞函数。

**改了什么**
- 新增 `macshot/Services/ThumbDebugLog.swift`：`enum ThumbDebugLog { static let isEnabled; static func log(_:) }`，只在 `SNIPSPOT_THUMB_LOG=1` 启动时写 `/tmp/snipspot_thumb.log`，平时零副作用。
- `FloatingThumbnailController` 里那份 `fileprivate func thumbLog` 删掉，9 处调用统一成 `ThumbDebugLog.log(...)`（注意闭包里不能写 `self?.ThumbDebugLog.log`，静态类型不是成员，编译会报 `has no member`）。
- 打点从 4 处补到 9 处：`hover enter`、`hover exit magnified=`、`magnify on/off`、`deferred=…`、`skip: pointer already inside card`、`schedule seconds/hover/target/win/mouse`、`fire`、`animateOut`、`pause`。

**实测（0.6.71 + 探针，复跑 0.6.70 同一场景）**
- 指针停在卡片 targetFrame 中心 (780,608)：`skip: pointer already inside card` → `hover enter` → `pause`，5 秒后卡片仍在。
- 移开：`hover exit magnified=false` → `schedule seconds=3` → `fire`，间隔 **3.199 秒** → 卡片消失。
- 与 0.6.70 数据一致，证明只是整理没改坏逻辑。

**发布**：commit `e441c8c`、tag `v0.6.71`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.71`。

**下一版建议**：浮窗这条线已经收得比较干净，下一版换回用户能看见的地方 —— 比如「捕获」页里 `OCR & QR 捕获` 这一行的说明还只有英文术语混排，以及「在编辑器中打开时：关闭预览」「点击预览：关闭」这两处「关闭 X」语义容易读错（关闭的是预览还是编辑器？），建议把这两行文案改成完整句子。


## 二十、0.6.72 已完成（设置页浮窗文案去歧义）

承接上一版建议：只改文案，**功能与行为零变化**，简繁两套同步，改的全是值、键不动。

**改了什么**（`macshot/zh-Hans.lproj/Localizable.strings`、`zh-Hant.lproj/Localizable.strings`）
- `Dismiss` / `Close preview` 都收成「关闭浮窗预览」——原来两处「关闭 / 关闭预览」看不出关的是浮窗还是编辑器
- `Keep in stack` →「留在浮窗里」；`Return to stack when editor closes` →「编辑器关闭后回到浮窗」
- `  Click on preview:` →「  点击浮窗预览时:」；`  When opened in Editor:` →「  在编辑器中打开截图时:」
- `  Multiple previews:` →「  多个浮窗预览:」
- `OCR & QR Capture:` →「OCR / 二维码捕获:」（不再中英混排）

改前确认过：这些键里除 `Open in Editor`（另有多处菜单复用，未动）之外，全部只在「设置 → 捕获」页使用，所以不影响别处。

**实测**
- 构建成功、装本机 `/Applications/一截.app` 为 **0.6.72**，打开「设置 → 捕获」截图复核：`OCR / 二维码捕获:`、`截图时播放提示音`、`多个浮窗预览:`、`点击浮窗预览时: 关闭浮窗预览`、`在编辑器中打开截图时: 关闭浮窗预览` 全部为新文案——`/tmp/cap_0672e.png`。

**踩的坑（重要，下次别再踩）**
- **偏好写盘 vs `defaults read` 会骗人**：`defaults write io.github.mufude.snipspot2 thumbnailAutoDismiss -int 5` 之后 `defaults read` 立刻读到 5，但 `plutil -p ~/Library/Preferences/io.github.mufude.snipspot2.plist` 仍是旧值，App 重启后 UI 也还是旧值——写只进了 cfprefsd 缓存，退出前被 App 自己的缓存覆盖掉了。可靠做法：**先 `pkill -9 -x SnipSpot2`，再写，再 `killall cfprefsd`，用 `plutil -p` 核对磁盘**。
- 数值型（`captureSoundVolume` 这种 float）连 `defaults write` + `killall cfprefsd` 都压不住，最后是 `plutil` 手工改文件才落地：`/usr/libexec/PlistBuddy -c "Set :captureSoundVolume 1.0" ~/Library/Preferences/io.github.mufude.snipspot2.plist`。
- optool 点复选框要点**方块本身**（本机 `捕获` 页约 (632,406)），点旁边的文字标签不生效；设置窗左上角 (418,124)、截图 2 倍像素，换算仍是「屏幕点 = 裁剪原点 + 图像像素/2」。
- 本机 0.6.72 实测后已复原成用户原来的设定：`thumbnailAutoDismiss=5`、`captureSoundVolume=1`、「截图时播放提示音」勾选（见 `/tmp/snd.png`、`/tmp/cap_0672e.png`）。

**发布**：commit `2f1a79a`、tag `v0.6.72`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.72`（资产 `SnipSpot2-0.6.72-universal.dmg`）。

**下一版建议**：向用户能立刻感知的地方走一步——「捕获」页整列控件是自上而下平铺的，浮窗那五项（自动消失 / 多个浮窗预览 / 点击浮窗预览时 / 在编辑器中打开截图时 / 位置）其实是一组，建议给它们加一个小标题「浮动预览」并整体缩进，这样设置页从 20 项的流水账变成 3~4 个可扫读的分组。

## 二十一、0.6.73 已完成（捕获页「浮动预览」分组）

承接上一版建议：把捕获页里跟浮窗有关的项收成一组，纯布局 + 一个新文案键，**行为与偏好零变化**。

**改了什么**（`macshot/UI/Windows/SettingsWindowController.swift`）
- 「捕获后显示浮动缩略图」从那个 5 个控件的 for 循环里摘出来（循环里剩 同时/复制后关闭编辑器/音量/默认移动选区/记住上次工具），改到新分组第一项。
- 分组前插 `sectionHeader(L("Floating Previews"))`，组内顺序：缩略图开关 → 自动消失 → 多个浮窗预览 → 点击浮窗预览时 → 在编辑器中打开截图时 → 位置 → 预览大小 → 黑边填充（全部沿用原有 `indented()`，缩进与左侧分组标题层级一致）。
- 组末（黑边填充）的 `setCustomSpacing` 由 8 改为 **18**，与下面「显示对齐辅助线」拉开距离，让「组到哪儿结束」看得出来。
- 新文案键 `"Floating Previews"`：en `Floating Previews`、zh-Hans `浮动预览`、zh-Hant `浮動預覽`（其余语言回落英文，和以往一致）。

**实测（0.6.73 装本机）**
- `/Applications/一截.app` 读数是 **0.6.73**。
- 设置 → 捕获：左侧出现灰色小标题「浮动预览」，紧随其后是「捕获后显示浮动缩略图」+六个下拉/滑杆行——`/tmp/grp3_0673.png`。
- 滚到组尾：「在预览中完整显示图片（黑边填充）」与「显示对齐辅助线」之间有明显空档，组边界清楚——`/tmp/grp2_0673.png`。
- 与 0.6.72 的 `/tmp/cap_0672e.png` 对比：原来缩略图开关夹在「记住上次选择的工具」后面、下面直接跟自动消失，没有任何分组提示。

**踩的坑**
- `/tmp/optool` 上一版结尾被我自己清掉了，这一版临时改用 `osascript -e 'click at {x,y}'` 点设置页 tab（可行，会返回点中的 AX 元素名），但**点复选框/滑杆位置不准，误把「记住上次选择的工具」取消勾选了一次**（`rememberToolChanged` 在关闭时还会 `OverlayView.resetRememberedTool()`，所以顺便清掉了「上次用的工具」记忆——这点已如实告知用户，值本身已勾回 `rememberLastTool=1`）。
- 设置页是 `AXScrollArea`，`key code 121` 和 `AXScrollDownByPage` 都翻不动页；最后写了个 15 行的 Swift 小工具 `/tmp/st/scroll.swift`（CGEvent 滚轮）才滚起来——以后要滚设置页就用它。
- 设置窗 `set size` 会被约束住，改窗口高度没用，只能滚。

**发布**：commit `13c73b4`、tag `v0.6.73`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.73`（资产 `SnipSpot2-0.6.73-universal.dmg`）。

**下一版建议**：捕获页现在有「捕获」「浮动预览」「输出」等分组，但下面那堆复选框（对齐辅助线 / 抓鼠标指针 / 双击复制 / 菜单里显示取色器…）仍然是一坨没有归属的散项，建议再分出一个「选区与辅助」组（对齐辅助线、边缘吸附、元素吸附 + 那条说明、默认移动选区、双击复制、隐藏操作提示），设置页就彻底变成可扫读的几段。

## 二十二、0.6.74 已完成（捕获页「选区与辅助」分组）

承接上一版建议的后半段：捕获页顶层散着的复选框也分组，**纯布局 + 一个新文案键，行为与偏好不变**。

**改了什么**（`macshot/UI/Windows/SettingsWindowController.swift`）
- 新 `sectionHeader(L("Selection & Snapping"))`，组内顺序：截图时默认移动选区（从顶部那个 for 循环里摘出来，循环只剩 同时打开编辑器 / 复制后关闭编辑器 / 音量 / 记住上次工具）→ 显示对齐辅助线 → 将选区边缘吸附到图像边界 → 增强浏览器和 Electron 元素吸附（含下方说明）→ 双击选区以复制 → 隐藏截图操作提示。
- 「在截图中捕获鼠标指针」「仅在指针所在的显示器上显示截图遮罩」留在组外，组尾 18pt、这两项之后 18pt，与「菜单里显示取色器」那一段拉开。
- 新文案键 `"Selection & Snapping"`：en `Selection & Snapping`、zh-Hans `选区与辅助`、zh-Hant `選區與輔助`。

**实测（0.6.74 装本机）**
- `/Applications/一截.app` 读数 **0.6.74**。
- 一屏内同时能看到两个组：「浮动预览」组（缩略图开关 + 六行）结束 → 空档 → 「选区与辅助」组（六项，元素吸附那条说明跟着走）——`/tmp/sel3.png`。
- 「截图时默认移动选区」已从 OCR 那一段移到选区分组首位，行为未变（勾选状态沿用 `Start captures in move mode`）。

**踩的坑**
- `/tmp/st`（上一版临时写的 CGEvent 滚轮工具）又是我自己清掉的，这版重建了一次；`scroll -16` 一步滚过头（一下到「输出」段），得 `scroll 12` 回滚才框住两个组——**下次滚设置页用 ±10~12 一次的步长**。
- 设置页顶部 tab 的高亮（蓝色底）在截图里有时还停在「通用」上，虽然内容是「捕获」。这是切换后未重绘的既有小毛病，与本版改动无关，记一笔留给以后修。

**发布**：commit `02cbb64`、tag `v0.6.74`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.74`（资产 `SnipSpot2-0.6.74-universal.dmg`）。

**下一版建议**：①「菜单里显示取色器 / 菜单里显示翻译 / 自动判断翻译方向 / 译文密度 / 译文下方保留原文」这一串也是天然一组，可加「菜单与翻译」小标题收掉；②顺手修设置页 tab 高亮不重绘的小毛病——切页时让 toolbar 的 selected item 同步刷新。

## 二十三、0.6.75 已完成（捕获页「菜单与翻译」分组）

把捕获页最后一段散项也分组，**纯布局 + 一个新文案键，行为与偏好不变**。

**改了什么**（`macshot/UI/Windows/SettingsWindowController.swift`）
- 新 `sectionHeader(L("Menu & Translation"))`，组内顺序：在菜单里显示取色器 → 在菜单里显示翻译 → 自动判断翻译方向（中 → 英 / 英 → 中）→ 译文密度 → 译文下方用小字保留原文。
- 「在截图中捕获鼠标指针」「仅在指针所在的显示器上显示截图遮罩」留在上一段（组外），「选区外不压暗」仍单独一行在「输出」之前；组尾 18pt、选区外不压暗之后 20pt。
- 新文案键 `"Menu & Translation"`：en `Menu & Translation`、zh-Hans `菜单与翻译`、zh-Hant `選單與翻譯`。

**实测（0.6.75 装本机）**
- `/Applications/一截.app` 读数 **0.6.75**。
- 一屏能看到「选区与辅助」组收尾（隐藏截图操作提示）→ 空档 → 抓指针 / 仅指针显示器两项 → 「菜单与翻译」组五项齐 → 选区外不压暗 → 「输出」段——`/tmp/menu1.png`。
- 捕获页现在的分组：捕获（顶部下拉/复选框）→ 浮动预览 → 选区与辅助 → 菜单与翻译 → 输出。

**踩的坑**
- `/tmp/st` 滚轮工具第三次被我自己清掉又重建（它只活在 /tmp）。**以后的结论：要么把 scroll 工具挪到项目 `tools/` 下随仓库走，要么每版开头先重建**——下一版建议里就办这个。
- Release notes 第一稿把「小字」打成了「小肠」，发出前自己抓回来了（`gh release create` 之前改的）。
- 设置页 tab 高亮不重绘的老毛病仍在（截图里内容已是「捕获」，蓝色高亮还留在「通用」）。

**发布**：commit `e80d2c3`、tag `v0.6.75`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.75`（资产 `SnipSpot2-0.6.75-universal.dmg`）。

**下一版建议**：①把 CGEvent 滚轮小工具正式收进仓库 `tools/scroll.swift`（`tools/build.sh` 旁边，附一行用法注释），以后测设置页不用每次重写；②修设置页 tab 高亮不重绘：切页时显式设置 `toolbar.selectedItemIdentifier` / 调 `window.toolbar?.validateVisibleItems()`，让高亮跟着内容走。

## 二十四、0.6.76 已完成（tab 高亮跟随内容 + 滚轮工具进仓库）

上一版建议的两件小事一起办了。

**改了什么**
- `SettingsWindowController.showTab(id:)`：切页后显式 `toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(id)`（不同时才设）并 `validateVisibleItems()`。以前只有「点 tab」这条路径由 AppKit 维护高亮，走菜单 / 恢复上次所选项（`showTab(id: previouslySelected)`，约 741 行）时高亮会留在旧页。
- 新增 **`tools/scroll.swift`**（仓库里，不再是 /tmp 的临时文件）：CGEvent 滚轮，参数 `[格数] [x] [y] [重复次数]`，附完整用法注释与「±10~12 一格」的经验值。用 `swiftc -O tools/scroll.swift -o /tmp/scroll` 编，**不参与 App 构建**（build.sh 只看 macshot/ 下的 .swift，已确认）。

**实测（0.6.76 装本机）**
- 打开设置默认停在「通用」：高亮在通用——`/tmp/tab0.png`。
- 点「捕获」：标题变「一截设置 · 捕获」，高亮同时移到捕获（修之前这里会留在通用）——`/tmp/tab1.png`。
- 再点「工具」→「关于」：两次高亮都正确跟随——`/tmp/tab2.png`、`/tmp/tab3.png`。
- `swiftc -O tools/scroll.swift -o /tmp/scroll` 编译通过，产物 55KB，仓库里只有 .swift 源码。

**踩的坑 / 需要记的**
- 之前看到的「高亮不重绘」有可能是 `osascript click at` 只派发了 action、没走 toolbar 的选中跟踪；不管成因是哪一种，显式同步后任何入口都一致，这个修法没副作用。
- 顺带确认 `tools/build.sh` 的编译源只在 `macshot/` 下，`tools/*.swift` 不会被误编进 App。

**发布**：commit `581893d`、tag `v0.6.76`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.76`（资产 `SnipSpot2-0.6.76-universal.dmg`）。

**下一版建议**：捕获页分组已经做完，回用户真正会碰到的地方——「设置 → 快捷键」页现在是一长列快捷键 + 「点击录制」按钮，录制状态只在按钮文字上体现，建议：① 正在录制的行整行高亮并显示「按下新快捷键…」；② 冲突（两个动作用了同一组合键）当场标红并给出「已被 XX 使用」的说明，而不是等用户按下去才发现两个动作一起触发。

## 二十五、0.6.77 已完成（快捷键录制态一眼可见）

上一版建议的第一件事：录制态只在按钮文字上体现，很容易没注意到自己还在录制。

**改了什么**（`macshot/UI/Windows/SettingsWindowController.swift`）
- 新增两个常量 `shortcutFieldFont`（13pt regular）/ `shortcutFieldRecordingFont`（13pt semibold），建行时显式给字段设字体，这样录制态加粗可以精确复原。
- `recordShortcut(_:)`：除原有「按钮标题改成 按下新快捷键…」外，`sender.bezelColor = .controlAccentColor`（按钮变蓝底），字段 `textColor = .controlAccentColor` + 加粗 + 显示「等待按键」。
- `stopShortcutRecording()`：复原按钮 title / bezelColor（nil），字段 textColor `.labelColor`、字体回 regular。**清除 / 重置 / Esc / 切页 都会走到这里**，所以三个入口的状态不会残留。
- 快捷键字段宽度 80 → 92（键盘快捷键 + 覆盖层/编辑器工具两处都用这个宽度）：中文状态字原来贴着边框。
- 文案：`Press keys...` → 简「按下新快捷键…」/繁「請按下新快捷鍵⋯」；`Waiting...` → 简「等待按键」/繁「等候按鍵」。

**实测（0.6.77 装本机，快捷键页第一行「捕获区域」）**
- 点「设置」后：字段变蓝加粗显示「等待按键」，按钮蓝底「按下新快捷键…」——`/tmp/sc4.png`。
- 按 Esc：字段回到「F1」灰字，「设置」按钮恢复灰底——`/tmp/sc5.png`。
- 录制态文案没有省略号陷阱：先写成「等待按键…」，截图里三点和截断符长得一样，改成不带省略号的「等待按键」才不歧义。

**踩的坑**
- 「等待按键…」在 13pt semibold、92pt 宽的框里其实没截断，但省略号和 NSTextField 的截断符肉眼同名，**中文状态字末尾别加省略号**。
- 中文状态字比「F1」「无」这类宽很多，字段宽度必须一起调，不然一录制就贴边。
- 这一版连编了三次（加宽一次、去省略号一次），每次都要重装再点一遍——下次这类纯样式调整，先在一次构建里把宽度和文案都定好。

**发布**：commit `de742ac`、tag `v0.6.77`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.77`（资产 `SnipSpot2-0.6.77-universal.dmg`）。

**下一版建议**：接着做上一版建议的第二件——快捷键冲突当场提示。现在 `HotkeyManager.assignHotkey` 返回 `displaced` 后只是把对方字段刷成新值（`None`），用户并不知道「原来那个动作被顶掉了」。建议把被顶掉的槽位名字收成一句提示条（例如「F1 已被其它动作使用，已从『捕获屏幕』移除」），显示在列表下方 3 秒后淡出，而不是静默改动。

## 二十六、0.6.78 已完成（快捷键冲突当场提示）

上一版建议的第二件：把「被顶掉」这件事说出来，别静默改掉别人。

**改了什么**（`macshot/UI/Windows/SettingsWindowController.swift`）
- 新属性 `shortcutConflictLabel` / `shortcutConflictHideWork`。
- `makeShortcutsTabView()`：在 `sectionHeader(键盘快捷键)` **正下方**插入一行 11pt 橙色提示，默认 `isHidden + alpha 0`（不占位）。
- 新方法 `showShortcutConflict(owner:displaced:)`：拼 `L("%1$@ is now used by %2$@. Removed from: %3$@")`（简「%1$@ 现在由「%2$@」使用，已从「%3$@」移除」/繁对应/en 原文），淡入 0.15s，3.5s 后 0.3s 淡出并隐藏；`DispatchWorkItem` 取消上一次，连点不会叠。
- 调用点：`recordShortcut` 的 keyDown 监视器里（拿到 `displaced` 之后）、`resetShortcut` 里。

**实测（0.6.78 装本机，把「捕获区域」故意录成 F2）**
- 提示条正常出现：橙色一行「F2 现在由「捕获区域」使用，已从「捕获屏幕」移除」，同时 捕获区域=F2、捕获屏幕=无——`/tmp/cf4.png`。
- 4 秒后再截：提示条已淡出、行位置回收，看不到残留——`/tmp/cf5.png`。
- 测试后已用 ↺ 把两项复原成 F1 / F2（`/tmp/cf9.png`），并核对磁盘 `plutil -p ~/Library/Preferences/io.github.mufude.snipspot2.plist`：`hotkeyKeyCode=122`(F1)、`hotkeyFullScreenKeyCode=120`(F2)。

**踩的坑（这版踩得最多，务必记）**
1. **提示条第一版放在列表底部（说明文字后面）**，列表有十几行，截图里根本看不到——移到标题正下方才有意义。
2. **`osascript click at` 在设置窗不是 key 的时候完全无效**；`click button "快捷键" of toolbar 1` 只派发 action、不改内容（窗口标题改了、内容没换），会得到「标题=快捷键、内容=通用」的假状态。可靠做法：`set frontmost to true` + `perform action "AXRaise" of window 1`，再用 `click at`。
3. 点 ↺ 复原时会**因为提示条占位/消失导致行位移**，坐标要按「提示条在场」和「提示条淡出后」两套算（差约 28pt）。这版就是靠两次重算才对上。
4. `defaults read io.github.mufude.snipspot2 hotkeyKeyCode` 会跑到**沙盒容器路径**去读并报 does not exist，但真实值在 `~/Library/Preferences/io.github.mufude.snipspot2.plist` 里——核对偏好一律用 `plutil -p` 读这个文件。

**发布**：commit `5d3b116`、tag `v0.6.78`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.78`（资产 `SnipSpot2-0.6.78-universal.dmg`）。

**下一版建议**：快捷键页的「覆盖层 / 编辑器工具快捷键」那一段和工具快捷键的录制（`recordToolShortcut`）还没接这套提示与录制高亮；下一版把它们对齐——同样用橙色冲突提示 + 录制态高亮，让三个快捷键区块行为一致。

---

## 二十七、0.6.79 已完成（撤销/重做与工具快捷键也进录制态）

**问题**：快捷键页只有「键盘快捷键」那一块点「设置」有反馈（0.6.77 的高亮），「撤销 / 重做」与「覆盖层 / 编辑器快捷键」两块点下去字段只变成「等待按键」文字、按钮毫无变化，看着像没接上。

**做法**（全在 `macshot/UI/Windows/SettingsWindowController.swift`）：
- `recordCommandShortcut` / `recordToolShortcut` 里补 `sender.bezelColor = .controlAccentColor`、按钮标题改成 `L("Press keys...")` / `L("Press key...")`、字段 `textColor = .controlAccentColor` + `font = shortcutFieldRecordingFont` + `L("Waiting...")`。
- `stopCommandShortcutRecording` / `stopToolShortcutRecording` 统一复原：`title = L("Set")`、`bezelColor = nil`、字段回 `displayString` + `.labelColor` + `shortcutFieldFont`。
- 两处字段创建时补 `field.font = Self.shortcutFieldFont`（命令块宽 100、工具块宽 92 保持原样）。
- 新增文案 `Press key...`：en 原文 / 简「按下按键…」/ 繁「請按下按鍵⋯」（与 0.6.77 一致，去掉末尾省略号避免和截断符混淆）。

**实测**：工具区点「铅笔 → 设置」→ 字段蓝底加粗「等待按键」、按钮蓝底「按下按键…」；Esc 复原为 P。录 `Y` 后字段变回黑色的 `Y`、字体回落常规；再点 ↺ 复原为 `P`，`plutil -p` 核对 `overlayToolShortcuts.pencil = "p"`。命令区点「撤销 → 设置」→ 字段「等待按键」、按钮「按下新快捷键…」，Esc 复原 `⌘Z`。

**踩坑**：
- 用 `/tmp/scroll` 滚动前要先把设置窗置前，否则滚轮落到背后的窗口上，截图会拍到别的内容、`click at` 也点空（这版因此白拍一张、多点一次）。
- 设置页滚轮会带惯性回弹，截图后再点按钮要按「当前截图的像素位置 ÷ 2 + 窗口原点」重新换算，直接沿用上一次的坐标会点到滚动区。

**发布**：commit `22e2b14`、tag `v0.6.79`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.79`（资产 `SnipSpot2-0.6.79-universal.dmg`）。

**下一版建议**：工具快捷键是单键、`ToolShortcutManager.setKey` 不做互斥，把同一个键设给两个工具后会静默重复（谁生效取决于字典遍历顺序）。下一版可在 `setKey` 里返回被顶掉的 action，在工具区块也用同一行橙色提示说明「V 现在由「选择与移动」使用，已从「铅笔」清空」。

---

## 二十八、0.6.80 已完成（工具快捷键抢键：清空 + 提示）

**问题**：工具快捷键是单键，`ToolShortcutManager.setKey` 只往字典里写，不做互斥；`rebuildCache` 里后写的覆盖先写的，于是把同一个键设给两个工具时，谁生效取决于 `Action.allCases` 顺序，用户完全看不出来。

**做法**：
- `macshot/Services/ToolShortcutManager.swift`：`setKey` 加 `@discardableResult`，返回 `[Action]`——写入前先扫一遍 `Action.allCases`，把键相同（且非空）的其他动作在字典里置 `""`，收集成 `displaced` 返回。这样「一个键只属于一个工具」从数据层面成立，不再依赖遍历顺序。
- `SettingsWindowController`：在 `sectionHeader(L("Overlay / Editor Shortcuts"))` 下方新增第二个橙色提示标签 `toolConflictLabel`（默认 hidden + alpha 0，不占位），与新属性 `toolConflictHideWork` 配对。
- 把 0.6.78 的展示/淡出逻辑抽成 `presentConflict(on:message:previousWork:)`，`showShortcutConflict`（全局热键）和新增的 `showToolConflict(owner:displaced:)` 共用；文案复用同一条 `%1$@ is now used by %2$@. Removed from: %3$@`，无需新字符串。
- 录制落键处取 `displaced`，先把被顶掉那几行的字段刷成「无」，再 `showToolConflict`；`resetToolShortcut`（点 ↺）也走同一套，因为恢复默认键同样可能抢走别的工具正在用的键。
- 提示放在本区块标题下而不是页面顶部的「键盘快捷键」区块：用户此刻正看着工具列表，放顶部等于看不见。

**实测**：把「箭头」录成 L（「线条」本就用 L）→ 橙色「L 现在由「箭头」使用，已从「线条」移除」出现，箭头 = L、线条 = 无；先后点两行 ↺ 复原 → 箭头 A、线条 L，提示已淡出消失；`plutil -p ~/Library/Preferences/io.github.mufude.snipspot2.plist` 核对 `overlayToolShortcuts = {arrow:"a", line:"l", pencil:"p"}`。

**踩坑**：
- `plutil -p` 读的是 plist 文件，`UserDefaults.set` 经 cfprefsd 异步落盘，点完 ↺ 立刻读会看到旧值（这版先读到了 `arrow:"l"`，等 2 秒后才对）。核对前要 `sleep 2`，或改看界面。
- 设置页是弹性滚动，滚轮停下后还会回弹几 pt，点按钮前要按最新一张截图重新换算坐标。

**发布**：commit `febfdce`、tag `v0.6.80`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.80`（资产 `SnipSpot2-0.6.80-universal.dmg`）。

**下一版建议**：「撤销 / 重做」这组命令快捷键走的是菜单键等价物（`EditorCommandShortcutManager`），`setShortcut` 同样不检测重复，两个命令可以绑到同一个 ⌘ 组合键上，实际只有菜单里排前面的那条生效。下一版把同样的 displaced 返回 + 本区块橙色提示补上，快捷键三个区块就彻底一致了。

---

## 二十九、0.6.81 已完成（撤销/重做抢键：同样清空 + 提示）

**问题**：`EditorCommandShortcutManager.setShortcut` 本来就会把和弦从别的命令上删掉，但**不返回被删的是谁**，界面上两条命令都显示同一个 ⌘Z，用户不知道谁被顶了；`reset` 更彻底——只删自己的偏好，若某条默认和弦已被别的命令占用，恢复后会重新出现「两条同键」的静默重复。

**做法**：
- `macshot/Services/EditorCommandShortcutManager.swift`：`setShortcut` 加 `@discardableResult` 返回 `[Action]`（filter 计数变化的那些）；`reset` 同样改为返回 `[Action]`——先 `removeObject`，再对 `action.defaultShortcuts` 逐个把同键从其他命令里摘掉并收集。
- `SettingsWindowController`：「撤销 / 重做」标题下新增第三个橙色标签 `commandConflictLabel`（配 `commandConflictHideWork`），`showCommandConflict(owner:displaced:)` 复用 0.6.80 抽出的 `presentConflict`，文案仍用 `%1$@ is now used by %2$@. Removed from: %3$@`，无需新字符串。
- 录制落键与 `resetCommandShortcut` 都取返回值、先把被顶掉那行的字段刷成「无」/新值，再弹提示。

**实测**：把「重做」录成 ⌘Z（「撤销」原本就是 ⌘Z）→ 橙色「⌘Z 现在由「重做」使用，已从「撤销」移除」，撤销 = 无、重做 = ⌘Z；点「撤销」的 ↺ → 反向提示「⌘Z 现在由「撤销」使用，已从「重做」移除」，撤销 = ⌘Z、重做 = 无；再点「重做」↺ → 恢复 ⇧⌘Z / ⌘Y，`plutil -p` 里 `editorCommandShortcuts.*` 已全部清空（回到默认）。

**踩坑**：
- 提示条出现/淡出会让本区块整体上下位移约 28pt，这版两次点 ↺ 都因为沿用上一张截图的 y 坐标而点到滚动区。**固定做法**：每次点之前重新截一张、按「像素 ÷ 2 + 窗口原点」现算，或干脆等提示淡出（约 4 秒）再点。
- `plutil -p` 读磁盘文件滞后于 cfprefsd，`sleep 2` 再读才准。

**发布**：commit `7169fd2`、tag `v0.6.81`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.81`（资产 `SnipSpot2-0.6.81-universal.dmg`）。

**下一版建议**：抢键提示现在三处都能显示，但都只在「设置窗内当场」可见。用户如果在截图覆盖层里按了个已被占用的键（例如把 `w` 给了「移动截图」又把 `w` 给别的工具的那一瞬间），没有任何反馈。下一版可在覆盖层闪一条同样的橙色提示（复用同一段文案），让「被抢」这件事在真正用键的地方也能看到。

---

## 三十、0.6.82 已完成（录制时按错键给说明，不再静默吞键）

**问题**：录制工具快捷键时带 ⌘/⌥/⌃ 的组合键会被 `return nil` 直接吃掉；录制撤销/重做时不带 ⌘ 的键同样静默丢弃。用户看到的是「按了半天没反应」，正是用户最讨厌的那类反馈缺失。

**做法**（`SettingsWindowController.swift`）：
- `recordToolShortcut` 的 keyDown：原 `guard !contains(.command) && !contains(.option) && !contains(.control)` 拆成显式 `if 命中修饰键 { showToolShortcutHint(L("Tool shortcuts must be a single key.")); return nil }`。
- `recordCommandShortcut` 的 keyDown：`guard modifiers.contains(.command)` 失败分支里，若 `semanticCharacter(for:)` 有值（说明是真按了字符键，不是修饰键本身），就 `showCommandShortcutHint(L("Command shortcuts need ⌘ plus a key."))`。
- 两个新函数都走 `presentConflict`，复用 0.6.81 的 `toolConflictLabel` / `commandConflictLabel`，**不打断录制**（字段仍停在「等待按键」）。
- 新增文案两条 × 三语：en 原文 / 简「工具快捷键只能是单个按键」「命令快捷键要按 ⌘ 加一个键」/ 繁对应。

**实测**：铅笔录制中点 ⌘S → 区块标题下橙色「工具快捷键只能是单个按键」，铅笔仍是「等待按键 / 按下按键…」，Esc 后回到 P；重做录制中按裸 Z → 「命令快捷键要按 ⌘ 加一个键」，重做仍是等待态，Esc 后回到 ⇧⌘Z / ⌘Y。`plutil -p` 核对 `hotkeyKeyCode=122`(F1)、`hotkeyFullScreenKeyCode=120`(F2) 未动。

**踩坑**：这版第一次点「重做」误点到上一行「关闭所有预览」的设置按钮（滚轮后的行位移 + 截图里的表头偏移），Esc 取消即可、无副作用；再次确认**每次点击前先截图现算坐标**。

**发布**：commit `8c10f2c`、tag `v0.6.82`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.82`（资产 `SnipSpot2-0.6.82-universal.dmg`）。

**下一版建议**：录制提示和抢键提示都靠同一行橙色标签，标签进/出场会让区块位移 ~28pt，测试脚本每次都得重算坐标。下一版可以把三处橙色提示改成「固定预留一行高度（默认透明、`isHidden` 不置 true）」的不占位布局——让提示出现时行位置不动，人眼看着更稳，脚本也好点。

---

## 三十一、0.6.83 已完成（提示行固定占位，不再挤动列表）

**问题**：三处橙色提示标签用 `isHidden` 切换，出现/隐藏等于插/删一行，下面整块列表会上下跳约 28pt。人眼看着晃，自动化脚本每次点按钮都得重算坐标（0.6.78/0.6.81/0.6.82 都在这里翻过车）。

**做法**（`SettingsWindowController.swift`）：
- 新增 `makeConflictRow() -> NSTextField`：`labelWithString("")`、字号 11、`systemOrange`、`lineBreakMode = .byTruncatingTail`、`alphaValue = 0`、`heightAnchor == 17`。**不用 wrapping label**（宽度变化会让高度浮动）。
- 「键盘快捷键」「撤销 / 重做」「覆盖层 / 编辑器快捷键」三处的标签创建统一替换成 `makeConflictRow()`，并删除各自的 font/color/alpha/isHidden 四行样板。
- `presentConflict` 去掉 `label.isHidden = false`；淡出完成回调里只 `label.stringValue = ""`，占位高度保留。

**实测**：在「快捷键」页记录前后两张全窗截图比对，触发「⌘Z 现在由「重做」使用，已从「撤销」移除」后，「撤销」行与「覆盖层 / 编辑器快捷键」标题的像素 y 与提示出现前**完全一致**（此前该行会下移约 28pt）。随后点两行 ↺ 复原（撤销 ⌘Z、重做 ⇧⌘Z / ⌘Y），`plutil -p` 中 `editorCommandShortcuts.*` 计数回到 0。

**代价与取舍**：每个区块标题下多留约 17pt 空白。这是「提示不挤列表」的必要成本，比行跳动的观感更可接受。

**踩坑**：这版点 ↺ 仍然两次点到滚动区——`screencapture -R` 的裁剪原点我只在第一次算了，滚动之后再点没重算（截图是 2 倍像素，必须 `图像 y ÷ 2 + 裁剪原点 y`）。**规矩**：每次 `click at` 前先截当前区域，现算坐标。

**发布**：commit `46ad5e2`、tag `v0.6.83`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.83`（资产 `SnipSpot2-0.6.83-universal.dmg`）。

**下一版建议**：设置页「快捷键」这一页已经很长（三组 + 十几行），滚起来容易找不到刚才那一行。下一版可以给它顶部分段（用「键盘快捷键 / 撤销重做 / 工具」做 sticky 分段标题或一个跳到分组的胶囊菜单），让三块的入口一屏可见。

---

## 三十二、0.6.84 已完成（快捷键页顶部分段跳转）

**问题**：快捷键页三组（全局热键 / 撤销重做 / 工具）共十几行，滚起来找不回刚改的那一行。

**做法**（`SettingsWindowController.swift`）：
- `makeShortcutsTabView()` 不再直接返回 `NSScrollView`，改为返回一个容器 `NSView`：顶部 `NSSegmentedControl`（标签 全局热键 / 撤销 / 重做 / 工具，`trackingMode: .selectOne`，`segmentStyle: .rounded`），下方是原来的 scroll（`scroll.top == jumper.bottom + 8`）。分段固定在滚动区之外，滚内容不动。
- 三处 `sectionHeader(...)` 的返回值存进新属性 `shortcutSectionAnchors: [NSView]`（顺序＝分段顺序）；`shortcutsScrollView` 存住 scroll。
- `jumpToShortcutSection(_:)`：取锚点，构造「以锚点顶端为顶、高＝可视区高」的矩形，交给 `clip.scrollToVisible(rect)`，再 `reflectScrolledClipView`。
- 新增文案 `Global Hotkeys` / `Undo / Redo` / `Tools`（简：全局热键 / 撤销 · 重做 / 工具；繁对应）。

**关键坑（连续翻车三次，务必复用）**：想「把某个子视图精确滚到顶部」时，**不要自己换算 clip/document 坐标**。这台机器上 documentView 是非翻转的 `NSStackView`、又被 `stack.topAnchor == clipView.topAnchor` 钉住，`doc.frame` 报 `(0,-1222,620,1667)`、`clip.bounds` 报 `y=538 / -566` 这类反直觉值：
- 用 `clip.bounds.origin.y + anchorInClip.y - 8` → 少滚约一屏，目标停在底部；
- 用 `animator().setBoundsOrigin` 动画 → 弹性约束把 bounds 改写，停在中途；
- 用 `anchorRect.maxY + 8 - clip.bounds.height`（按 doc 坐标）→ 直接滚进文档上方的空白区（截图全空）。
最终有效且与坐标系无关的做法：**构造「锚点以上一屏高」的矩形交给 `clip.scrollToVisible`**，最小滚动一屏，锚点自然贴顶，且两端会被自动夹紧（工具组在文档末尾时贴底、全局热键组自动回到 0）。

**实测**：点「撤销 / 重做」→ 该标题贴可视区顶、撤销/重做两行完整露出；点「工具」→ 「覆盖层 / 编辑器快捷键」贴顶、工具列表露出；点「全局热键」→ 回到页面最顶。调试用的 `SNIPSPOT_JUMP_LOG` 日志（写 `/tmp/snipspot_jump.log`）在验证完后已删除。

**发布**：commit `60b0ca9`、tag `v0.6.84`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.84`（资产 `SnipSpot2-0.6.84-universal.dmg`）。

**下一版建议**：分段控件现在只有「跳转」功能，但用户在页面里手动滚动时高亮不会跟着变——滚到工具组里，顶部还高亮着「全局热键」。下一版可监听 `NSScrollView` 滚动事件（`NSView.boundsDidChangeNotification`），按当前可视区位置反向同步分段选中态，让分段控件真正充当「位置指示器」。

## 三十三、0.6.85 已完成（顶部分段高亮跟随手动滚动）

**需求**：上一版留下的「下一版建议」——手动滚动快捷键页时，顶部 `NSSegmentedControl` 的高亮要跟着变，成为位置指示器。

**实现**（`SettingsWindowController.swift`）：
- `makeShortcutsTabView()` 里给 `shortcutsScrollView.contentView` 打开 `postsBoundsChangedNotifications`，用 `NotificationCenter` 监听 `NSView.boundsDidChangeNotification`（object 就是那个 clip），回调 `syncShortcutJumperToScrollPosition()`；新增属性 `shortcutJumper`、`shortcutScrollObserver`、`isJumpingToShortcutSection`、`shortcutSectionAnchors`。
- `jumpToShortcutSection(_:)` 进入时把 `isJumpingToShortcutSection` 置 true，`DispatchQueue.main.async` 里复位，避免点击跳转引起的滚动又去回写高亮。
- 反推当前段：`let visible = clip.documentVisibleRect`，对每个分组标题判断 `visible.maxY - anchor.frame.maxY <= 12`，最后一个满足的就是当前段。

**踩坑记录（重要，下次别重犯）**：
1. `clip.convert(anchor.bounds, from: anchor)` —— 实测随滚动**完全不变**（日志里 anchor0~2 恒为 `(18,432,54,13)` / `(18,-142,…)` / `(18,-260,…)`），因为 documentView 是非翻转 `NSStackView` 且被 `stack.topAnchor == clipView.topAnchor` 钉住，换算不可信。**不要再用 convert 求滚动内位置。**
2. 想当然用 `clip.bounds.height - top`（视口高度减锚点顶）→ 得到恒定 0 / 574 / 692，同样失效。
3. 唯一可靠：`clip.documentVisibleRect` 本来就是文档坐标，锚点 `anchor.frame`（相对 stack）也是文档坐标，两者直接比大小即可。日志实证：滚动后 `vis.origin.y` 从 602 变到 522，`anchor.frame` 恒定（如 1654 / 1080 / 962），差值为负即「已越过视口顶」。

**实测**：进快捷键页 → 高亮「全局热键」+「键盘快捷键」标题；滚 5 格 → 撤销/重做标题仍在下方，仍高亮「全局热键」（正确）；再滚 10 格 → 高亮「工具」且工具列表露出；点「撤销 / 重做」段 → 标题贴顶、高亮切到该段；再回滚 15 格 → 高亮回到「全局热键」。四态截图 `/tmp/b2.png`（全局热键）、`/tmp/b4.png`（工具）、`/tmp/b5.png`（点击跳转撤销/重做）、`/tmp/b6.png`（回滚后复位）。调试日志代码与 `/tmp/snipspot_jump.log` 已在正式构建前删除。

**发布**：commit `4ed9d40`、tag `v0.6.85`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.85`（资产 `SnipSpot2-0.6.85-universal.dmg`）。

**下一版建议**：分段控件的 `selectedSegment` 现在是「滚到谁就选谁」，但对超长段落（工具组一屏装不下）滚到工具组中间时高亮仍是「工具」，看不出剩余内容——可以在分段控件右侧加一条极细的竖直「进度条」（滚动位置 / 文档总高），或用 `NSSegmentedControl` 的三个段按段落实际高度做加权宽度，让用户一眼知道「现在在哪、还剩多少」。

## 三十四、0.6.86 已完成（分段控件右侧滚动位置指示条）

**需求**：上一版的「下一版建议」——分段高亮只能回答「在哪一段」，回答不了「这一段还剩多少」（工具组一屏装不下）。

**实现**：
- 新文件 `macshot/UI/Windows/ShortcutScrollIndicator.swift`：`NSView` 子类，画一条 5pt 高的圆角轨道（`quaternaryLabelColor` 45%）+ 蓝色滑块（`controlAccentColor` 75%）。`visibleFraction` 决定滑块长度，`progress` 决定位置；`visibleFraction == 0` 时整条不绘制。
- `SettingsWindowController.swift`：`shortcutScrollIndicator` 属性；`makeShortcutsTabView()` 里固定宽 150、高 12，与分段控件垂直居中、左距分段 14pt（**不要用 trailing 撑满整行**，实测会变成一条横贯窗口的粗条，很丑）。
- `updateShortcutScrollIndicator()`：`docHeight = documentView.bounds.height`、`viewHeight = clip.bounds.height`；`progress = 1 - (documentVisibleRect.minY - doc.bounds.minY) / (docHeight - viewHeight)`。
- 触发点：`syncShortcutJumperToScrollPosition()` 开头无条件调用（跳转期间也刷）、`jumpToShortcutSection` 跳完再调一次、`makeShortcutsTabView` 末尾 `DispatchQueue.main.async` 里先 `layoutSubtreeIfNeeded()` 再调一次。

**踩坑记录**：
1. **方向算反了**：文档视图是非翻转的，`documentVisibleRect.minY` 在顶部时是**最大值**（=docHeight-viewHeight），滚到底才是 0。第一版按 `1 - ...` 的反面写，结果滑块一直贴左。日志实测 `docH=1667 viewH=445 vis=(0,1062,...)`，1062 是滚过的位置、`maxOffset = 1222`。
2. **首次绘制会画成全宽**：布局未完成时 `docHeight` 还是 0/445，走到「内容不足一屏」分支把 `visibleFraction` 设成 1，于是滑块=整条。改为 `visibleFraction = 0`（不画）+ async 里 `layoutSubtreeIfNeeded()` 后再量一次，彻底解决。
3. 自绘条宽度一定要收窄（150pt）。第一次用 `trailing == container.trailing - 20` 撑满 388pt，深灰滑块看起来像一条横贯窗口的黑条。

**实测**（设置窗 620×600，`/tmp/e5.png` 顶部、`/tmp/e6.png` 点「撤销 / 重做」、`/tmp/e3.png` 滚到底）：顶部 → 滑块贴最左、长约 25%；点「撤销 / 重做」→ 滑块移到中偏右、高亮同步；滚到底（工具组末尾「裁剪」）→ 滑块贴最右。

**发布**：commit `6b1b39d`、tag `v0.6.86`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.86`（资产 `SnipSpot2-0.6.86-universal.dmg`）。

**下一版建议**：这条指示条现在只能看、不能摸。可以把它做成可拖拽/可点击的迷你滚动条——点轨道任意位置直接跳过去（`scrollToVisible` 一屏高矩形，和分段跳转同一套姿势），拖动滑块连续滚动；这对「工具组有 30 行，想快速到中间某几行」的场景明显比滚轮快。

## 三十五、0.6.87 已完成（指示条可点可拖）

**需求**：上一版的「下一版建议」——指示条只能看不能摸。

**实现**（`ShortcutScrollIndicator.swift` + `SettingsWindowController.swift`）：
- 指示条新增 `onSeek: ((CGFloat) -> Void)?`、`resetCursorRects()` 注册 `.pointingHand`、`mouseDown/mouseDragged/mouseUp`。
- 点击轨道空白处 → 滑块中心对齐鼠标（`dragOffset = thumbWidth/2`）后立刻 seek，并进入拖拽态，可以接着拖；按在滑块上 → 记录 `dragOffset = mouseX - thumb.minX`，拖动时保持「抓哪拖哪」的相对位置，不跳。
- 新增 `scrollShortcuts(toProgress:)`：`scrolled = -clip.bounds.origin.y`、`target = maxOffset * progress`、`delta = target - scrolled`，然后 **`clip.setBoundsOrigin(NSPoint(x:.., y: -target))`** + `reflectScrolledClipView`；最后 `syncShortcutJumperToScrollPosition()` 让分段高亮跟着走。
- 指示条新增 `isTracking`（= 正在拖拽），`updateShortcutScrollIndicator()` 在拖拽期间直接 return，避免外部回写进度和手指打架。

**踩坑记录**：
1. **方向又反了一次**：`clip.bounds.origin.y` 的实测值是**顶部 0、底部 -1222**（不是 `documentVisibleRect.minY` 那套「顶部 1062」的数）。第一版沿用 `1 - progress` 的映射，点中间完全不动（日志 `cur=0.0 target=677 delta=677`，scrollToVisible 往看不见的方向滚，被夹在顶部）。
2. 先用 `scrollToVisible(一屏高矩形)` 实现，拖拽时日志出现 `cur` 在 -346/-875 之间来回跳——每次只前进一段，跟手性差。换成**直接 `setBoundsOrigin`（不带 animator）** 后一次到位、拖动顺滑。注意：HANDOFF 第三十二节记的「setBoundsOrigin 死路」指的是 `animator().setBoundsOrigin`（动画版），**非动画版是有效的**。
3. 拖动时如果让 `updateShortcutScrollIndicator` 照常回写 progress，滑块会被实际滚动位置反复修正，产生抖动；加 `isTracking` 门禁解决。

**实测**（`/tmp/j1.png` 点 60% 位置、`/tmp/h2.png` 拖到底、`/tmp/h3.png` 点最左回顶；`SNIPSPOT_SEEK_LOG` 临时日志已删）：
- 点轨道 x≈60% → 页面滚到 60%（工具组「选择与移动」附近），滑块同步、分段高亮「工具」。
- 按住拖到最右 → 滚到底（工具组末尾「裁剪」），滑块贴右。
- 点最左端 → 回到顶部（「键盘快捷键」标题 + 捕获区域行），滑块贴左、高亮「全局热键」。

**发布**：commit `a225ac5`、tag `v0.6.87`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.87`（资产 `SnipSpot2-0.6.87-universal.dmg`）。

**下一版建议**：三段分段控件和这条指示条现在是两套并行的导航，但用户真正想找的往往是「某个具体动作」，不是「哪一段」。下一版可以在分段控件和指示条之间放一个搜索框（`NSSearchField`）：输入「上传」「OCR」「移动截图」直接过滤快捷键行（`isHidden` 切换），一次滚轮都不用。

## 三十六、0.6.88 已完成（快捷键页搜索过滤）

**需求**：上一版的「下一版建议」——用户想找的是「某个具体动作」，不是「哪一段」。

**实现**（`SettingsWindowController.swift` + 三语 `Localizable.strings`）：
- 顶部那行变成「分段控件 + 搜索框 + 位置指示条」：`search.leading == jumper.trailing + 12`、`search.trailing <= indicator.leading - 12`、`indicator.leading == container.trailing - 170`（指示条改右边距定位，不再依赖搜索框宽度）。
- `NSSearchField`（11pt、`.small`、`placeholderString = 搜索快捷键`）；用 `NSControl.textDidChangeNotification`（object = search）做即时过滤——**不能用 delegate**，本类已经以 `NSTextFieldDelegate` 身份服务文件名输入框，再遵循 `NSSearchFieldDelegate` 会 `invalid redeclaration of controlTextDidChange` + 类型不匹配。
- 每行构造时登记 `registerShortcutSearchRow(row, keywords: "\(label) \(当前键位)")`；`shortcutSections` 由 `stack.arrangedSubviews` 按 `shortcutSectionAnchors` 的索引切分成三段。
- `applyShortcutSearch(_:)`：逐段先统计命中（`rowKeywords` 用 `ObjectIdentifier` 做 key），命中行留存、其余行隐藏；**整段没命中就把段标题、说明、复选框一起隐藏**；随后滚回顶部、重排、更新指示条与分段高亮。
- 末尾弹性 spacer 在过滤时必须隐藏，否则剩余几行会被顶到页面底部（实测第一版就是这样）。
- 无命中时显示居中灰字「没有匹配的快捷键」（`shortcutEmptyLabel`，加在 container 上、`scroll.top + 80`）。

**踩坑记录**：
1. `NSSearchField.action` + `sendsSearchStringImmediately = true` 在本机实测**不会**逐字触发（要回车或点 ×），必须用 `textDidChange` 通知。第一版只挂 action，输入完全没反应。
2. delegate 路线走不通（见上），别再加协议。
3. 隐藏行后 `NSStackView` 仍保留末尾 spacer 的弹性，结果是「两条结果贴着页面底部」；显式 `spacer.isHidden = !query.isEmpty` 才顶到顶部。

**实测**：`/tmp/k1.png` 布局（分段 / 搜索框 / 指示条三者同排）、`/tmp/o1.png` 输入「3」→ 只剩「从剪贴板固定 F3」「显示 / 隐藏贴图 ⇧F3」两行且从顶部排、工具段整段收起、`/tmp/p1.png` 输入无意义串 → 「没有匹配的快捷键」。注意：中文输入法在**候选未上屏**时不会触发过滤（marked text 阶段收不到文本变化），上屏后立刻生效，这是 AppKit 行为，不是 bug。

**发布**：commit `de3aa3f`、tag `v0.6.88`、Release `https://github.com/MufuDe/SnipSpot2/releases/tag/v0.6.88`（资产 `SnipSpot2-0.6.88-universal.dmg`）。

**下一版建议**：搜索只按「动作名 + 当前键位」文本匹配，用户敲「⌘」或「shift」这种键名查不到。下一版可以把键位拆成可搜索的词（`⌘` → "command/cmd/命令"，`⇧` → "shift/上档"），并在命中行右侧多显示一句「所在分组」；再加个「⌘F 跳到搜索框」的键位，键盘党就不用去点。
