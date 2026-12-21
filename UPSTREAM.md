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

## 还没改的（排到后续版本）

- 界面里仍有 `macshot` 字样（菜单、设置标题、关于窗口、45 个 Swift 文件里有硬编码），见 0.2.0
- `UTTypeIdentifier` / 文档类型仍是 `com.sw33tlie.macshot.project`
- 上传功能（Google Drive / imgbb / S3）与翻译保留上游行为
- Sparkle 框架仍编译在包里，但已不启动、无更新源

## 同步上游时的注意

每次 `git merge upstream/main` 之后先跑 `./tools/build.sh`，重点看上面两个已修补的文件是否被上游改写——被改回去就要重新打补丁，否则编译直接挂。
