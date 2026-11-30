<div align="center">
  <img src="Artwork/Preview.png" width="128" height="128" alt="Icon Shadow 图标">
  <h1>Icon Shadow</h1>
  <p>为替换用的 macOS 应用图标添加阴影并调整透明边距。</p>
  <p><a href="README.md">English</a> · 简体中文</p>
</div>

拖入图片或 macOS 应用，调整图标主体尺寸和阴影，再导出可用于 Finder 替换图标的 ICNS。所有图像处理都在本机完成，不会上传素材。

<p align="center">
  <img src="docs/screenshots/comparison-zh-Hans.png" width="960" alt="应用图标模式：原始与处理后图标对比，以及实时图稿和阴影调整面板">
</p>

<p align="center">
  <img src="docs/screenshots/folder-zh-Hans.png" width="960" alt="文件夹图标模式：原生 Finder 配色与苹果比例应用徽标定制">
</p>

## 功能

- **应用图标模式**：拖入图片或 `.app`，自动裁切透明边距、按主体比例缩放、应用连续圆角遮罩并添加校准过的 macOS 原生高斯阴影。
- **文件夹图标模式**：拖入任意图片或 `.app`，一键生成按苹果官方 `47%` 比例校准的彩色**应用徽标**，或基于 macOS Vision 智能去背的三层**原生浮雕**文件夹图标。
- **原生零色差配色与内衬纸页**：默认与 7 款 Finder 标签色（红、橙、黄、绿、蓝、紫、灰）直接由系统 `QLThumbnailGenerator` 原厂渲染，支持彩色色轮自定义取色，以及空文件夹 / 有文件（内衬白纸）外观切换。
- **一键应用与导出**：在文件夹模式下可直接点击**应用到文件夹…**（`⇧⌘A`）写入目标文件夹，也可随时导出 1024 × 1024 PNG 与多分辨率 ICNS。
- 使用系统解码器导入 PNG、ICNS、JPEG、TIFF、HEIC、GIF、BMP、ICO、WebP 等图片，并支持 SVG、PDF 原生栅格化。
- 原图与处理结果对比，支持自动 / 浅色 / 深色预览背景。
- macOS 26、macOS 27 预设，简体中文与英文跟随系统语言。

## 系统要求

macOS 14 或更新版本，支持 Apple silicon 和 Intel Mac。

## 安装

打开正式版 DMG，将 **Icon Shadow** 拖入 **Applications（应用程序）**，然后从应用程序文件夹启动。

## 使用

1. 将图片或 `.app` 应用拖入窗口，也可以使用 **文件 → 打开…**（`⌘O`）。
2. 使用默认预设，或在右侧面板调整图稿和阴影。
3. 在右侧面板底部选择**导出 PNG…**（`⇧⌘E`）或**导出 ICNS…**（`⌘E`），也可从文件菜单导出。

点击工具栏的月亮／太阳按钮可直接切换预览背景。动态图取第一帧，PDF 取第一页；SVG、PDF 保留比例和透明度，按最长边 1024 px 栅格化。AVIF、相机 RAW 等额外格式取决于当前 macOS 的解码支持，位图仍限制为每边不超过 8192 px。导入应用时只读取 Finder 图标，不会启动或修改应用。

导出默认沿用源文件名，仅切换扩展名。拖动滑块时使用轻量预览，松手后恢复 1024 px 清晰预览；导出始终按 1024 × 1024 渲染。

在 Finder 中选中导出的 ICNS 并复制。打开目标应用的**显示简介**窗口，选中左上角的小图标，再粘贴。

受系统保护的应用可能不允许替换图标。Icon Shadow 负责生成图标文件，不会修改已安装应用的内容。

## 预设与已有阴影

macOS 26、27 预设目前使用相同的外部阴影参数，根据系统图标样本校准：1024 px 画布、824 px 图稿主体、25% 黑色阴影、15 px 高斯模糊，以及向下 8 px 偏移。它们处理静态轮廓与阴影，玻璃材质和内部光照保留自原图。测量过程和来源见[渲染研究](docs/RenderingResearch.md)。

原图已有阴影时，可将**阴影透明度**设为 0，避免再次叠加。若要保留已处理图标的完整画布，同时关闭**裁切透明边距**和**适配图标形状**，将缩放设为 100%，位置归零。已经合成进图像的阴影无法可靠地自动分离；放大低分辨率素材也不会恢复细节。

## 从源码构建

需要 Xcode 27.1 或更新版本，以编译分层应用图标。运行时没有第三方依赖。

打开 `IconShadow.xcodeproj`，选择 **IconShadow → My Mac**，按 `⌘R` 运行。也可以构建本地 Release 版本：

```sh
./scripts/build.sh
open 'build/Icon Shadow.app'
```

运行渲染与导出测试：

```sh
swift test
```

Swift Package 用于独立测试渲染引擎；编辑和构建应用请使用 Xcode 工程。应用运行在 macOS App Sandbox 沙盒下，采用 Swift 6、SwiftUI、AppKit、Core Graphics、Core Animation 和 Core Image，并在进程内原生生成 ICNS。

Developer ID 签名、公证和 DMG 打包流程见[发布说明](docs/Releasing.md)。应用图标源文件为 [Artwork/IconShadow.icon](Artwork/IconShadow.icon)，可用 Icon Composer 编辑。

## 参与贡献

欢迎提交 Issue 和 Pull Request。报告渲染问题时，请附上素材格式和尺寸、macOS 版本、参数，以及预期和实际效果的截图；仅分享你有权公开的素材。提交代码修改前，请运行 `swift test` 并完成应用构建。

## 致谢

- [macOSicons Icon Toolkit](https://macosicons.com/editor/toolkit)：工作流程参考。
- [macicon](https://github.com/DarkRader/macicon)：图标打包参考。
- [iccir 的 macOS 图标模板](https://gist.github.com/iccir/053ebec1ad3a53fad3dbfbf76743ea94)：原始渲染测量参考。

## 许可证

[MIT](LICENSE)。
