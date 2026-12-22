# SnipSpot2

基于 [macshot](https://github.com/sw33tLie/macshot)（GPL-3.0）的定制版截图 / 录屏工具，原生 Swift + AppKit，无 Electron。

> **本仓是 fork**：上游作者是 [sw33tLie](https://github.com/sw33tLie)，版权归其所有。相对上游改了什么、同步上游要注意什么，全在 [UPSTREAM.md](UPSTREAM.md)。按 GPL-3.0 分发，**发布二进制时必须同时提供源码**。

## 能力（继承自 macshot）

- 区域 / 窗口 / 全屏 / 多屏截图，滚动截长图
- 19+ 标注工具：箭头（5 种）、矩形 / 椭圆、文字、画笔、高亮、编号标记、马赛克 / 模糊 / 擦除打码、测量、放大镜、聚光灯、取色、贴纸
- 自动识别并打码隐私信息（邮箱、电话、卡号、API Key）
- 录屏 MP4（最高 120fps）/ GIF，系统声音 + 麦克风，带完整视频编辑器（时间线、裁剪、字幕）
- OCR（Apple Vision）+ 翻译，二维码识别
- 美化背景（渐变）、历史记录可重新编辑标注、贴图置顶
- 40+ 语言，含简体中文

## 编译 / 打包

```bash
git clone https://github.com/MufuDe/SnipSpot2.git
cd SnipSpot2

# 需要 Xcode 26+（上游代码在 Xcode 26 的 Swift 前端口径下有两处需要修补，已修）
./tools/build.sh            # 用工程里的版本号
./tools/build.sh 0.1.1      # 顺手改版本号再编
```

产物：`build/Build/Products/Release/SnipSpot2.app` 与 `../SnipSpot2-<版本>-universal.dmg`（universal，arm64 + x86_64）。

签名用的是本机证书 `SnipSpot Local Signing`（没有就用 `-` 临时签名）。**换签名后 macOS 会要求重新授权屏幕录制**：系统设置 → 隐私与安全性 → 屏幕录制，把 SnipSpot2 移除再重新添加。

## 系统要求

macOS 12.3+，Apple Silicon / Intel。

## 与 SnipSpot（自研版）的关系

- `SnipSpot`（Swift 自研 + C# Windows 移植）继续独立维护，走双端统一路线
- `SnipSpot2` 是本仓：以 macshot 为底座，优先把功能做深（mac 单端）
- 两个产品互不覆盖：`SnipSpot.app` 与 `SnipSpot2.app`、两套 bundle id、两套配置目录

## 版本

- `0.4.3`：工具条重组 —— 取消/移动/拷贝/保存/固定搬到横排并单独分组，反转颜色/调整/美化/移除背景挪到竖排，横排新增「更多操作」控制竖排显隐（默认收起）；贴图右键菜单中文化并支持单张阴影；状态菜单加全局贴图阴影；贴图编辑带上缩放状态
- `0.4.2`：贴图「编辑」改成原地 overlay（工具条浮在贴图原位、选区外不遮罩），确认只换贴图内容不进剪贴板/历史；工具条常驻 6 个色点并带 1–9 角标
- `0.4.1`：截图选区外不再压暗、直接露出实时桌面；编辑窗口贴着图片走不再大片灰底；调色板色块加 1–9 数字角标
- `0.4.0`：参数条接上键盘（1–9 选色、[ ] 调粗细），贴图贴回原位置并去掉圆角
- `0.3.0`：键位换成 SnipSpot 那套（F1 系截图、F3 系贴图），补上「截屏即复制」「显示/隐藏所有贴图」「暂停所有快捷键」
- `0.2.0`：界面里的 macshot 痕迹清干净 —— 40 套语言包 3356 处品牌词、菜单 / 关于页 / 权限引导、URL scheme 改成 `snipspot2://`、UTI 换成自己的、菜单栏图标换成 App 图标的白线条版、去掉「检查更新」
- `0.1.0`：fork 基线，改名 / 换图标 / 切断自动更新 / 新增一条命令的构建脚本 / 修好 Xcode 26 编译
