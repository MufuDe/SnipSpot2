# 上游说明（必读）

本项目是 [sw33tLie/macshot](https://github.com/sw33tLie/macshot) 的 fork，按 **GPL-3.0** 继续开源。

- 上游版本基线：`main` @ 2026-12-20（v4.5.0-beta.4，取的是当时最新提交）
- 许可证：GPL-3.0，见 [LICENSE](LICENSE)。**分发本项目的二进制时，必须同时提供完整源码。**
- 上游作者的版权与作者身份保留不动，本仓只叠加自己的改动。

## 相对上游的改动（0.1.0）

| 位置 | 改动 |
| --- | --- |
| `macshot.xcodeproj` | `MACSHOT_PRODUCT_NAME` → `SnipSpot2`，`MACSHOT_BUNDLE_ID` → `io.github.mufude.snipspot2`，`MARKETING_VERSION` → `0.1.0`，`CURRENT_PROJECT_VERSION` → `1` |
| `macshot/Info.plist` | `SUFeedURL` 清空；麦克风 / 语音识别权限文案改成 SnipSpot2 |
| `macshot/AppDelegate.swift` | `SPUStandardUpdaterController(startingUpdater: false)` —— 不再跟随上游自动更新，否则我们发的包会把自己升级成原版 macshot |
| `macshot/Model/Annotation.swift` | 箭头/圆的交点计算拆表达式，Xcode 26 的 Swift 前端否则报 type-check 超时 |
| `macshot/UI/Editor/Video/VideoTimelineView.swift` | 对齐吸附的候选数组显式标 `[Double]`，Xcode 26 下会被推断成 `[Any]` 而报 4 个类型错 |
| `macshot/Assets.xcassets/AppIcon` | 换成 SnipSpot2 自己的图标 |
| `.github/workflows/` | 删除（那是上游发 appcast、跑自测的流水线） |
| `tools/build.sh` | 新增：一条命令编译 + 用本机证书签名 + 打 dmg |

## 0.6.8 追加

- 编辑器（独立窗口）里 ⌘S 原来什么都不做：菜单里只有 ⇧⌘S = 存储项目、⌥⇧⌘S = 存储为，跟 macOS「⌘S 保存 / ⇧⌘S 另存为」的惯例相反，用户按 ⌘S 会以为按钮坏了。改成 `存储项目 = ⌘S`、`将项目存储为… = ⇧⌘S`；顶栏按钮提示文案同步从「(⇧⌘S)」改成「(⌘S)」，40 套语言里的这处快捷键字样一并替换。
- 截图 overlay 里的 ⌘S 仍是「存图片」（`OverlayView.keyDown`），语义没变。

## 0.6.7 追加

- 主菜单原来是硬编码英文（`File` / `Edit` / `Close Window` / `Cut` / `Copy` / `Paste` / `Delete` / `Select All` / `About SnipSpot2` / `Quit macshot`），中文环境下回落到英文。全部改成 `L(...)`，`Quit macshot` 顺带改成 `Quit SnipSpot2`（品牌词之前的漏改）。
- 「移动到应用程序」弹窗（从 DMG 里直接双击运行时出现）四条文案同样接入 `L()`，带 `%@` 的说明文字改走 `String(format:)`，保留占位符。
- 11 个新词条补齐 38 套语言（`en` 为基准，其余人工翻译），`plutil -lint` 全部通过。

## 0.6.6 追加

- 工程文件扩展名 `.macshot` → **`.snipspot2`**：`MacshotProjectFile.fileExtension = "snipspot2"`，旧后缀放进 `legacyFileExtension`；`isProjectURL(_:)` 两个后缀都认，`AppDelegate.handleOpenURLs` 从「后缀相等」改成走 `isProjectURL`，所以双击 / 拖 Dock / 命令行打开旧项目照样进编辑器。`Info.plist` 的 `UTTypeTagSpecification` 同时登记 `snipspot2` 与 `macshot`（同一个 UTI，逐张旧文件仍由本 App 打开）。**文件里的 `formatIdentifier` 不动**，只是文件名变了；从旧文件打开后直接 ⌘S 还是写回原 `.macshot`，不强行改名。

## 0.6.5 追加

- **去掉 App Sandbox**（`macshot.entitlements` 删掉 `com.apple.security.app-sandbox`）。原因：沙盒里写不了 `/Applications`，「应用内下载 + 自动替换」做不到。代价与处理：新增 `macshot/Services/SandboxMigration.swift`，首次启动把沙盒容器里的偏好（补缺不覆盖）和截图历史（不覆盖同名）搬回 `~/Library/Preferences`、`~/Library/Application Support`。实测屏幕录制权限没有掉，不用重新授权。
- 新增 `macshot/Services/UpdateDownloader.swift`：直连 GitHub Releases 在国内实测只有 379 B/s，所以带镜像兜底 —— 9 秒内拿不到 200KB 就依次切 `gh-proxy.com`、`ghproxy.net`（实测 3.3 MB/s / 137 KB/s）。`UpdateChecker.install()` 走完 下载 → `hdiutil attach` → `ditto` 覆盖 `/Applications/SnipSpot2.app` → `xattr -cr` 摘 quarantine → `AppDelegate.relaunchApp()`。
- 「发现新版本」弹窗的首按钮从「下载」改成「下载并安装」；新增进度浮窗（转圈 + 进度条 + 百分比文案）。

## 0.6.4 追加

- 修 bug：`OverlayView` 是池化复用的，`screenshotShifted` / `moveScreenshotMode` / `screenshotMoveStart*` 上一张截图置 true 后没清，下一张一开始「移动选区」就是灰的。在 `reset()` 里补齐这几个状态的清理。
- 新增 `macshot/Services/UpdateChecker.swift`：不再走 Sparkle（`SUFeedURL` 已清空、`startingUpdater: false`），直接拉 `api.github.com/repos/MufuDe/SnipSpot2/releases` 比对 tag 版本。「自动检查更新」变成真开关：启动后延迟 6s、24h 节流查一次；「检查测试版更新」控制是否纳入 prerelease。状态栏菜单加「检查更新…」，设置里打开开关时也会立刻查一次。发现新版弹窗给「下载（DMG）/ 发布说明 / 稍后」，已最新则提示当前版本。

## 0.6.3 追加

- `ToolbarButton`/`ToolbarButtonView` 新增 `isDisabled`：图标 alpha 降到 0.32、不响应悬停与点击；`screenshotShifted || moveScreenshotMode` 时把「移动选区」置灰（底片已经变过，挪框对不上），工具提示改成「移动选区（画面已移动，不可用）」。`ToolbarButton.tooltip` 因此从 `let` 改成 `var`。
- 图标缓存 key 补上 alpha —— 原来只算 RGB，禁用态的降透明图标会命中不透明缓存，看起来完全没变灰。
- 「移动截图」换成自绘图标 `_custom.moveblock`（虚线取景框 + 实心箭头），SF Symbol 里没有合适的，`photo` 容易被读成「打开图片」。
- 四点校正加角点放大镜 `drawQuadLoupe()`：4 倍、半径 52pt、沿「角点→四边形中心」反方向摆放、带十字准星（中心留空）和紫方框定位，只在拖角点时出现。

## 0.6.2 追加

- 「移动截图」语义改成**整块搬**：框和框里的画面一起挪，框外背景完全不动。实现是 `stampFrame(base:dx:dy:)` —— 底图原样铺满，只把「原框那块内容」按同样位移贴回新框位置，所以不会出现背景跟着飘、也不会累积重采样。
- 为此 `selectionRect` 的 `private(set)` 放开，`screenshotMoveStartRect` 记住起手矩形用于裁剪和边界钳制。
- 补齐中文：`Move Screenshot`/`Move Screenshot: drag to move frame and image`/`Move Screenshot: off` 三条在 `zh-Hans.lproj/Localizable.strings`（新 key 忘了加译文会直接回落英文）。

## 0.6.1 追加

| 位置 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/OverlayView+ScreenshotMove.swift`（新增） | 「移动截图」：框不动、把冻结帧里的内容按位移重新合成，只重绘选区内；以拖拽起点底图为基准重算，不累积重采样 |
| `macshot/UI/Overlay/OverlayView.swift` | 加 `moveScreenshotMode` / `screenshotMoveStartImage` / `screenshotMoveStartPoint` / `screenshotMoveTick` / `quadWFieldRect` / `quadHFieldRect`；mouseDown / Dragged / Up 与光标四处早退分派；`repositionToolbars` 去掉 `private` 供扩展调用 |
| `macshot/UI/Toolbar/ToolbarDefinitions.swift` | 横排工具条在「移动选区」后加「移动截图」（`photo` 图标），动作 `.moveScreenshot` |
| `macshot/UI/Overlay/OverlayView+FourPoint.swift` | 四点底栏重排：提示文字移到栏体**上方**单独一行（原来压着「复位/取消」）；栏内改成 复位 / 宽 高 输入框 / 取消 / 校正；输入框手填过后固定按手填值出图，`quadLayoutBar()` 统一算控件 rect；提交后自动切到「移动截图」模式并重建工具条 |

坑：四点提交后只调 `repositionToolbars()` 不会重建按钮，`moveScreenshotMode` 的选中态要 `rebuildToolbarLayout()` 才生效，否则「移动截图」按钮不亮但行为已经生效。

## 0.6.0 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/Services/Perspective.swift` | 新增：`CIPerspectiveCorrection` 做单应性变换（`warp(cg:quad:outSize:)`），`naturalSize(quad:scale:)` 按四条边的均值算输出尺寸，退化四边形按面积拦掉 |
| `macshot/UI/Overlay/OverlayView+FourPoint.swift` | 新增：四点模式全流程 —— 进入/退出、四个角点拖动（22pt 抓取半径）、整体拖动、预览面板（拖动时 80ms 节流重算）、底栏（复位/取消/校正 + 提示）、键盘（⏎ 校正、Esc 取消、Tab 换点、方向键微调、R 复位、1–4 选点）、`commitQuadCorrection()` 出图后把结果贴回包围盒并换成新选区 |
| `macshot/UI/Overlay/OverlayView+TranslateBlockMenu.swift` | 新增：译文块右键菜单 —— 复制这块译文 / 只复制这块原文 / 重新翻译这块（重翻后重排块并重算选框） |
| `macshot/UI/Overlay/OverlayView.swift` | 新增四点模式状态（`quadMode`/`quadPoints`/`quadOutSize`/`autoQuadMode` 等）、`draw()` 顶部走 `drawQuadMode()`、mouseDown/Dragged/Up/keyDown/光标分派、工具条动作 `.fourPointCorrect`、`quadPrepareChrome()`/`quadApplySelection()`/`quadClearAnnotations()` 三个内部桥（扩展拿不到 private 成员）；`hasPendingSelectionAction` 计入 `autoQuadMode`；译文块右键在色轮分支之前 |
| `macshot/UI/Toolbar/ToolbarDefinitions.swift` | 新增 `ToolbarButtonAction.fourPointCorrect`，右侧竖排工具条加一枚 `perspective` 图标按钮 |
| `macshot/AppDelegate.swift`、`OverlayWindowController.swift` | 状态栏菜单「四点校正」（`showFourPointInMenu` 可关）、`pendingQuadMode` → `setAutoQuadMode()`，选完区域直接进四点模式 |
| `zh-Hans/zh-Hant Localizable.strings` | 新增四点校正与单块菜单的全部文案 |

### 迁移时踩的坑

- `Annotation.hitTest` 对 `.translateOverlay` 落到 `default: return false`，右键菜单第一版永远拿不到块 —— 改成按 `boundingRect` 判断。
- 菜单启动的那轮 `showToolbars` 是关的（`autoQuadMode` 算 pending 动作），校正完必须手动打开，否则工具条再也不出现。
- `quadMode = true` 要在 `quadPrepareChrome()` 之前，否则重新定位时工具条还按"可见"算一遍，四点模式下会留着工具条挡画面。
- 校正出图后尺寸变了，旧的宽高角标要 `dismissResolutionBox()` 撤掉，否则显示的还是校正前的数字。

## 0.5.6 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/OverlayView.swift` | 新增 `showOverlayToast()`（1.4 秒自动消失的轻提示），复制成功后弹「已复制」；`updateCursorForPoint` 里译文框内一律 `NSCursor.arrow`（不再误导成还能拉框）；新增 `translateCloseRect`（框右上角 20pt 关闭叉），画在选区边框之后，并接进 `hitTest` / `isPointOnChrome` / `mouseDown`（点一下等同 Esc 关闭） |
| `macshot/zh-Hans.lproj/Localizable.strings`、`zh-Hant` | 新增 `"Copied"` 翻译（已复制 / 已複製） |

## 0.5.5 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/OverlayView.swift` | `hasTranslateBlocks`：有译文块时 `shouldAllowSelectionResize()` 为假、不画手柄、不进选区拖动模式；新增 `translateBaseSelection`（翻译前用户拉的框）与 `expandSelectionToFitTranslateBlocks()`，翻译完成/改字/复原后按译文块并集重算 `selectionRect`；`hitTest` 里改字面板、操作条提到工具条之前（修「拖框后按钮点不动」）；`repositionToolbars()` 里重排操作条 |
| `macshot/UI/Overlay/OverlayView+Popovers.swift` | `performTranslate` 记下 `translateBaseSelection`，翻译完成 `fit` 后撑选框 |
| `macshot/UI/Overlay/TranslateEditSheet.swift` | 每块改成 `NSTextView`（多行、可滚动、按文字量给 3–6 行高度），一次列出全部译文块；Esc 放弃、⌘↩ 提交 |
| `macshot/Services/TranslateBlockLayout.swift` | 宽度取 `max(单行文字宽, 原始 OCR 宽)` 并封顶视图宽；高度下界回到原始块高（含保留原文的 0.8 倍），字变短能缩回 |
| `macshot/Model/Annotation.swift` | 新增 `translateBaseWidth`（原始 OCR 宽度），随拷贝一起复制 |
| `macshot/Services/TranslationOverlay.swift` | 建块时写入 `translateBaseWidth` |

## 0.5.3 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/Services/TranslateBlockLayout.swift`（新增） | 译注块排版：宽度按单行文字量撑开（封顶视图宽），高度按换行后的实际需求，撑高的块把下面顺延；顶边不动 |
| `macshot/UI/Overlay/OverlayView+Popovers.swift` | 翻译完成后 `TranslateBlockLayout.fit(anns, maxWidth: bounds.width - 12)` |
| `macshot/UI/Overlay/OverlayView.swift` | 改字提交后同样重排（字数变了块跟着长大）；新增 `translateMachineText` 记录机器译文与 `restoreTranslateEdit()` |
| `macshot/UI/Overlay/TranslateEditSheet.swift` | 左下角「复原」按钮（已是机器译文时置灰），点击＝写回机器译文并关闭 |

## 0.5.2 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/TranslateEditSheet.swift`（新增） | 改字面板：标题 + 原文预览 + NSTextView + 取消/确定；Esc 放弃、Cmd+Return 提交 |
| `macshot/UI/Overlay/TranslateActionBar.swift` | 新增 `onEdit` 与「改字」按钮，排在「只看原文」后面 |
| `macshot/UI/Overlay/OverlayView.swift` | `showTranslateEditSheet()` / `closeTranslateEditSheet()` / `commitTranslateEdit()`；面板注册为 chrome，且 **hitTest 必须排在操作条之前**（面板会压在条上）；改字后只替换「译文」段，原文段保留 |

## 0.5.1 追加

| 文件 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/OverlayView.swift` | 翻译操作条注册为 chrome：`hitTest` / `isOverlayChromeRoot` / `isPointOnChrome` / `mouseDown` 四处放行，鼠标在选区外也能点按钮 |
| 同上 | `showTranslateActionBar()` 里补 `makeKeyAndOrderFront` + `makeFirstResponder(self)`，修「Esc 要先点一次」 |
| 同上 | `layoutTranslateActionBar()` 贴底时翻到选区上方，x 方向 clamp 到屏幕内 |

## 0.5.0 追加

| 位置 | 改动 |
| --- | --- |
| `macshot/UI/Windows/SettingsWindowController.swift` | 左下角署名从上游作者 `sw33tLie` 改为 `MufuDe`（上游署名保留在「关于」页）；修掉「译文密度」标签因 key 带前导空格而不翻译的问题 |
| `macshot/Services/TranslationOverlay.swift` | 新增 `mergeIntoParagraphs`：OCR 逐行结果按「行距小 + 左边界齐 + 同语言」并成段落再翻，框变高、字号跟着变大；每条注释始终存「译文 + U+001E + 原文」 |
| `macshot/Services/TranslationService.swift` | 密度系数上调到 0.86 / 0.74 / 0.60 |
| `macshot/UI/Overlay/TranslateActionBar.swift` | 新增：翻译后贴在选区下方的操作条 —— 按住看原文 / 只看原文（可切回）/ 复制译文 / 译文连排 / 复制双语 / 双语连排 |
| `macshot/UI/Overlay/OverlayView.swift` | 操作条的显示、定位、暂存译文（`translateStash`）与剪贴板写入 |

## 0.4.9 追加

| 位置 | 改动 |
| --- | --- |
| `macshot/UI/Overlay/OverlayView.swift` | 从菜单栏「翻译」进来的一轮默认折叠工具条（`translateSessionHidesToolbars`），不挡译文；撤销译文即恢复 |
| `macshot/Services/TranslationService.swift` | 逐块检测语言：中文块翻英文、其它语言翻中文（`translateBatchAuto` / `autoTarget`）；新增密度档位 `densityLevel`、保留原文 `keepOriginal`、分隔符 U+001E |
| `macshot/Services/TranslationOverlay.swift` | 走自动方向；译文密度按档位算字号；保留原文时把块底边下沉 0.8 倍块高放那行小字 |
| `macshot/Model/Annotation.swift` | `drawTranslateOverlay` 支持两段式：译文 + 更小更淡的原文；`components(separatedBy:)` 拆分 |
| `macshot/UI/Windows/SettingsWindowController.swift` | 捕获页新增「自动判断翻译方向」「译文密度」（贴合/普通/宽松）「保留原文」三项 |

## 0.4.8 追加

| 位置 | 改动 |
| --- | --- |
| `tools/build.sh` | **签名身份修正**：原来写的 `"SnipSpot Local Signing"` 本机不存在，`codesign` 静默失败 → 产物全是 ad-hoc 签名，cdhash 每次编译都变，TCC 授权随之失效（「权限给了却截不了图」的真凶）。改为本机唯一的 `"IceLite Local Signing"` 后 designated requirement 落在证书上，跨构建稳定 |
| `macshot/AppDelegate.swift` | 状态栏菜单新增「翻译」（受 `showTranslateInMenu` 控制）；`registerAll` 传入取色器回调 |
| `macshot/UI/Windows/SettingsWindowController.swift` | 捕获页新增「在菜单里显示翻译」勾选，切换即时重建菜单 |
| `macshot/Services/HotkeyManager.swift` | 新增取色器快捷键槽位，默认 ⌃⌥C |
| `macshot/Services/TranslationService.swift` | 翻译改三端点链式兜底（clients5 → gtx → MyMemory）并记住可用端点，避开 gtx 在 app 内稳定 429；目标语言改为跟随系统语言 |
| `macshot/UI/Toolbar/ToolOptionsRowView.swift` | 取色器参数条的色值改成可点击输入框 `OptionsHexField`，手打 `#RRGGBB` 回车即设为当前色；编辑期间暂停悬停回写 |
| `macshot/UI/Overlay/OverlayView.swift` | 新增 `applyHexColorFromOptionsRow(_:)`：解析手打色值 → 设当前色；有选中标注改选中，否则改最后一笔（可撤销） |

## 0.4.7 追加

| 位置 | 改动 |
| --- | --- |
| `UI/Overlay/StandaloneColorPicker.swift`（新增） | 独立取色器：不截图、不框选区，每块屏幕一个透明 `NSPanel`（层级 257），直接读窗口下方的实时像素；放大镜 + 十字线 + 色值胶囊，点一下复制并退出，右键 / Esc 取消 |
| `StandaloneColorPicker.pollMouse` | 60Hz 定时器读硬件鼠标位置来驱动刷新 —— `mouseMoved` 送给非激活面板并不可靠，实测会「十字线和放大镜停在打开瞬间的位置」 |
| `StandaloneColorPicker` 退出 | 关掉后把焦点还给打开前的那个前台 App，别让用户莫名停在空的 SnipSpot2 上 |
| `AppDelegate.rebuildStatusBarMenu` | 菜单里插一项「取色器」（`eyedropper`），受 `showColorPickerInMenu` 控制，默认开；`rebuildStatusBarMenu` 从 `private` 放开以便设置里即时重建 |
| `SettingsWindowController` 捕获页 | 新增「在菜单里显示取色器」勾选，切换后立刻重建菜单 |
| `PixelReader` / `NSColor(hexString:)` | 单像素读取与 `#RRGGBB` 解析抽成公共工具 |
| 语言包 | `Show Color Picker in the menu`、`Click to copy · Esc to cancel` |

## 0.4.6 追加

| 位置 | 改动 |
| --- | --- |
| `OverlayView.isCanvasPointInsideFrozenFrame` | 只有**选区**里才是冻结帧（预览层被遮罩裁过），选区外露出的是实时桌面 —— 取色器据此分流 |
| `OverlayView.sampleLiveScreenColor` | 选区外取色改用 `CGWindowListCreateImage(1×1, .optionOnScreenBelowWindow, 自己的窗口号)` 抓实时像素，排除自己的覆盖层 |
| `OverlayView.pixelColor(from:x:y:)` | 从 `sampleColor` 里抽出来的单像素读取，冻结帧和实时屏幕共用 |
| `OverlayView.mouseMoved` | 取色器悬停就把色块/色值刷到参数条（只读数，不动当前颜色）；格式菜单弹出期间冻结 |
| `ToolOptionsRowView` 拷贝格式 | 「拷贝」右键弹 Hex / RGB / HSL 菜单，选完立刻按该格式复制并记住（`samplerCopyFormat`） |
| `OptionsPillButtonView` | 右键菜单在 `rightMouseUp` 里弹 —— 在 `rightMouseDown` 里弹会被紧跟的 mouseUp 当成点了第一项 |

## 0.4.5 追加

| 位置 | 改动 |
| --- | --- |
| `OverlayView.toolHasOptionsRow` | 取色器（`.colorSampler`）也有了参数条 —— 以前它是唯一吸了色没地方看的工具 |
| `OverlayView.applyColorSampler` | 取色逻辑从 `mouseDown` 里抽成方法，加 `silent`：拖动过程中不弹「已设为 XX」提示，只刷参数条；同时记 `lastSampledColor/Hex` |
| `OverlayView.mouseDragged` | 取色器按住拖动 = 连续取色（带修饰键时仍走原来的拖选/拖动逻辑） |
| `ToolOptionsRowView.addColorSamplerReadout` | 取色器参数条：色块 + Hex + 「拷贝」「存入色板」+ 操作提示；`updateSamplerReadout()` 原地刷新不走重建 |
| `OverlayView.copySampledHexToPasteboard` / `stashSampledColorToPalette` | 复制色值到剪贴板 / 存进自定义色板第一个空位（满了覆盖第 1 格） |

## 0.4.4 追加

| 位置 | 改动 |
| --- | --- |
| `ToolbarDefinitions.bottomButtons` | 聚光 / 表情 / 取色器 / 测量 从横排搬到右侧竖排，单独一组（前面一条横分隔线）；横排只留常用的标注工具 |
| `ToolbarDefinitions.bottomButtons`（颜色） | 横排那 6 个常驻色点 + 颜色按钮删除 —— 颜色是工具属性，不是全局属性 |
| `ToolOptionsRowView.rebuild(for:)` | 用得到颜色的工具（铅笔/直线/箭头/矩形/椭圆/记号笔/文字/序号/放大镜/马赛克/聚光）在参数条最前面出现「当前色方块 + 6 个预设色点」，点色点等于按数字键 1–6；`updateSwatchColors()` 会跟着刷新方块底色 |
| `OverlayWindowController` 窗口不透明度 | `installScreenshot` 原来无条件把窗口设成 `isOpaque = true` + 黑底；这才是「选区外一片死黑/冻结」的真凶。现在按「禁用选区外的阴影」设置决定：开着就保持透明窗口 |
| `ScreenshotOverlayRootView.setPreviewMask` | 冻结帧预览层按选区加遮罩：选区里是冻结帧，选区外直接是活的桌面（视频、动画都在动） |
| `OverlayView.draw` | 选区描边外圈加 1px 淡投影 + 内侧 1px 半透明白描边，不压暗时边界也清楚 |

## 0.4.3 追加

| 位置 | 改动 |
| --- | --- |
| `ToolbarDefinitions.bottomButtons` | 横排工具条最前面新增一组会话/输出按钮：取消、移动选区、拷贝、保存、固定（贴图），后面跟一条竖分隔线，再排标注工具 |
| `ToolbarDefinitions.bottomButtons`（尾部） | 新增「更多操作」按钮（`toggleRightToolbar`），前面也有一条竖分隔线；点一下开合右侧竖排工具条 |
| `ToolbarLayout.rightToolbarVisible` | 竖排工具条的显隐状态，存 `UserDefaults`，**默认收起** |
| `ToolbarDefinitions.rightToolbarActions` | 竖排顶部只留「在新窗口里编辑」+ 一条横分隔线；底部新增一组「反转颜色 / 调整 / 美化 / 移除背景」，前面同样一条横分隔线（这四项以前挂在横排尾巴上） |
| `ToolbarButton.isDivider` + `ToolbarStripView.ToolbarDividerView` | 分组分隔条：横排里画竖线、竖排里画横线，占 9pt 槽位，不参与点击；`ToolbarStripView` 用 `itemViews` 统一排布与计数 |
| `OverlayView.toolbarAnchorView(for:)` | 调整/分享这类弹层原来锚在固定按钮上；竖排收起时退回「更多操作」按钮，弹层不会飘到角落 |
| `SettingsWindowController` | 「横排工具条动作」分组为空时整段不再显示（否则只剩标题和一个空网格） |
| `PinWindowController` 右键菜单 | 原来硬编码英文（Copy to Clipboard / Save As... / Close），改成走 `L()`，中文下是「拷贝 / 存储为... / 关闭」 |
| `PinWindowController` 阴影 | 新增单张阴影开关（右键「显示阴影」），并记成单张覆盖；`pinShadowEnabled` 是全局默认 |
| `AppDelegate` 状态菜单 | 新增「贴图阴影」全局开关：切换后所有**没被单独设置过**的贴图跟着变，单张设置过的保持自己的选择 |
| `OverlayWindowController.installPinEdit` | 合成贴图时按贴图当前窗口尺寸拉伸绘制 —— 缩放过（如 133%）的贴图进编辑，看到的就是屏幕上那一版，确认后也不会跳回 1:1 |

## 0.4.2 追加

| 位置 | 改动 |
| --- | --- |
| `PinWindowController.openInEditor` | 贴图「编辑」不再开独立编辑窗口，改为调用 `AppDelegate.beginEditingPin` 走截图 overlay：工具条浮在原位、选区就是贴图本身、选区外不遮罩，和首次截图完全同一套交互 |
| `OverlayWindowController.installPinEdit` | 把贴图画进全屏截图的对应矩形，再把该矩形设为初始选区；`pinEditTarget` 非空即表示本次是「编辑贴图」会话 |
| `OverlayWindowController.overlayViewDidConfirm` | 命中贴图编辑分支时只做 `captureSelectedRegion()` + 写回贴图，**不进剪贴板、不进历史**，确认后贴图位置尺寸不变、只换内容 |
| `OverlayWindowController.dismiss` | 会话结束时清空 `pinEditTarget`。overlay 控制器是按屏复用的，不清会在下一次普通截图里被误判成「编辑贴图」，把选区静默写回贴图 |
| `AppDelegate.applyPendingPinEditIfNeeded` | 起 overlay 后按贴图窗口 frame 找相交屏幕、换算局部坐标并取交裁剪，再装进对应控制器 |
| `ToolbarDefinitions.bottomButtons` | 颜色按钮后面常驻前 6 个预设色点（`paletteColor`），带 1–9 角标文案，点一下等于按对应数字键选色 |
| `ToolbarButtonView.drawBadge` / `ToolbarStripView.setButtons` | 色点右下角画数字牌（9.5pt 圆牌、7 号字、明度反转 + 描边）；`setButtons` 首次构建也要传 `badgeText`，否则只有 `updateState` 路径有角标 |
| `OverlayView.handleToolbarAction` | 新增 `.paletteColor(index)` → `applyPaletteColorByDigit`，有选中标注改选中，否则改最后一个标注 |

## 0.4.1 追加

| 位置 | 改动 |
| --- | --- |
| `OverlayView.draw`（选区就绪后） | 选区外不再覆盖冻结帧、不再压 0.45 黑：只在选区里画冻结的那一帧，外面直接透明露出实时桌面。开关是设置里的「选区外不压暗」，默认开；关掉回到老行为（整屏冻结 + 压暗） |
| `OverlayView.selectionOutsideShadowDisabled` | 默认值改为 `true`，且用 `object(forKey:) as? Bool ?? true` 判断（`bool(forKey:)` 缺失即 false，默认值会失效，0.4.0 已经踩过同一个坑） |
| `SettingsWindowController` | 该开关的勾选回显同步默认值；中英文案改成「选区外不压暗（直接露出桌面）」 |
| `DetachedEditorWindowController.show` | 编辑窗口尺寸贴着图片走：最小尺寸从 800×400 降到 360×260，窗口 = 图片 + 顶栏/工具条/内边距，不再出现一大片灰底把别的区域盖住 |
| `DetachedEditorWindowController` 标题 | `macshot Editor · HH:mm:ss` → `<App 名> 编辑 · HH:mm:ss`（0.2.0 改品牌时漏掉的一处硬编码） |
| `ColorPickerView.drawPresetDigitBadge` | 调色板前 9 个色块右下角加 1–9 数字角标，对应「主键盘按数字直接选色」；角标底色按色块明度反转 + 反差描边，白/黄/黑上也看得清 |

## 0.4.0 追加

| 位置 | 改动 |
| --- | --- |
| `OverlayView.applyPaletteColorByDigit` | 数字键 1–9 选调色板颜色：有选中标注改选中的，否则改最后一个标注，画布空着只影响下一笔；改标注前打快照进撤销栈 |
| `OverlayView.nudgeStrokeWidth` | `[` / `]` 步进 ±1pt（1–30），选中标注时同时改它们；走 `pushPropertyChangeUndo`，可 ⌘Z |
| 键位判定 | 用物理键码（`[`=33、`]`=30、数字 18/19/20/21/23/22/26/28/25）而不是字符 —— 中文输入法下 `]` 会变成 `】`，字符比较会失效（实测踩到） |
| `ToolOptionsRowView.refreshStrokeValue` | 键盘调粗细后只刷滑块和「Npt」标签，不重建整行（不抢焦点、不闪） |
| 冲突规则 | 数字键先让给工具单键；量尺工具的 1/2 横竖预览保留 |
| `PinWindowController.draw` | 贴图去掉 6pt 圆角：直角裁切 + 直角细边 |
| `PinPlacement.current` | 默认值从「屏幕中心」改为「原截图位置」；注意不能用 `integer(forKey:)` 判默认（键缺失时返回 0 = screenCenter） |
| zh-Hans / zh-Hant | 补上 0.3.0 三个新菜单项的译文 |

## 0.3.0 追加

| 位置 | 改动 |
| --- | --- |
| `HotkeyManager` 默认键位 | 换成 SnipSpot 那套：F1 区域截图、F2 全屏、⌘F1 截图即复制、⇧F1 快速保存、F3 贴剪贴板、⇧F3 显隐贴图、⇧⌘T OCR、⇧⌘R 录区域、⇧⌘H 历史面板 |
| `HotkeyManager` 新 slot | `.captureAndCopy`（14）、`.togglePins`（15），都进设置里可改键 |
| `HotkeyManager.isPaused` | 新增全局暂停（`hotkeysPaused`），重启后仍生效 —— register 时直接不注册 |
| `AppDelegate` | 新增 `captureAndCopy` 动作（走 overlay 的 autoConfirm 模式：选完直接进剪贴板，不开编辑器）、`togglePins`、`toggleHotkeysPaused` |
| 状态菜单 | 新增「截屏并复制（⌘F1）」「显示 / 隐藏贴图（⇧F3）」「暂停所有快捷键（勾选项）」，键位跟着当前设置显示 |
| `PinWindowController` | 新增 `pinsHidden` 全局开关 + `setHiddenByToggle`：隐藏只 orderOut 不销毁；隐藏期间新贴的图保持隐藏 |

## 0.2.0 追加

| 位置 | 改动 |
| --- | --- |
| `*.lproj/Localizable.strings`（40 套语言） | 品牌词 `macshot` → `SnipSpot2`，共 3356 处；署名 URL 与 bundle id 用占位符保护，未被误改 |
| 所有 `L("…")` 文案 | 品牌词同上；菜单「About macshot」→「About SnipSpot2」；状态栏兜底标题、VoiceOver 描述、复制诊断信息前缀一并改 |
| `BuildVariant.swift` | `displayName` → `SnipSpot2` / `SnipSpot2 Offline` |
| URL scheme | `macshot://` → `snipspot2://`（Info.plist 注册 + 代码文档 + 设置里的开关文案）；解析走 `url.host`，逻辑不变 |
| `Info.plist` | UTI `com.sw33tlie.macshot.project` → `io.github.mufude.snipspot2.project`；文档类型名 → `SnipSpot2 Project`；URL 类型名 → `SnipSpot2 Actions` |
| 关于页 | 仓库链接与跳转改到 `github.com/MufuDe/SnipSpot2`；新增一行上游署名「Fork of macshot by sw33tLie · GPL-3.0」 |
| `NSHumanReadableCopyright` | 改成 `SnipSpot2 — fork of macshot (GPL-3.0) by sw33tLie` |
| 菜单栏图标 | `StatusBarIcon` 换成 App 图标的白线条版（模板图 SVG：四角取景角标 + 准星 + 四向刻度），深色栏自动反白 |
| 状态菜单 | 删掉「检查更新…」项（更新已切断，留着只会弹错） |

## 还没改的（有意保留，别当漏改）

- 文件内的 `formatIdentifier`（`com.sw33tlie.macshot.project`）——它是磁盘格式标识，改了上游存的项目文件就读不出来（文件名后缀 0.6.6 已经换成 `.snipspot2`），旧 `.macshot` 后缀继续兼容
- `UserDefaults` 键名前缀、GCD 队列标签、临时文件名前缀、XPC 服务名 `macshotOCR`、日志 subsystem（`com.sw33tlie.macshot*`）
- 源码目录名 `macshot/`、target 名 `macshot` / `macshotOCR`（改名会动 pbxproj 全量引用，收益低风险高）
- 上传（Google Drive / imgbb / S3）与翻译保留上游行为

## 同步上游时的注意

每次 `git merge upstream/main` 之后先跑 `./tools/build.sh`，重点看上面两个已修补的文件是否被上游改写——被改回去就要重新打补丁，否则编译直接挂。
