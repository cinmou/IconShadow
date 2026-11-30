<div align="center">
  <img src="Artwork/Preview.png" width="128" height="128" alt="Icon Shadow icon">
  <h1>Icon Shadow</h1>
  <p>A native macOS utility for adding shadows and padding to replacement app icons.</p>
  <p>English · <a href="README.zh-Hans.md">简体中文</a></p>
</div>

Drop in an image or a macOS application, adjust the icon’s size and shadow, and export an ICNS ready to use in Finder. Icon Shadow runs locally and does not upload your artwork.

<p align="center">
  <img src="docs/screenshots/comparison-en.png" width="960" alt="App Icon mode: original and processed icons with live artwork and shadow controls">
</p>

<p align="center">
  <img src="docs/screenshots/folder-en.png" width="960" alt="Folder Icon mode: custom macOS folder icon with native Finder colors and App Logo badge">
</p>

## Features

- **App Icon mode:** Add calibrated macOS drop shadows, continuous-corner masking, and automatic transparent-edge trimming to images or `.app` icons.
- **Folder Icon mode:** Create custom macOS folder icons with full-color **App Logo** badges (calibrated to Apple's `480 px` / `47%` ratio) or native 3-layer **Embossed** glyphs with macOS Vision smart subject cutouts from any image or `.app`.
- **Native folder colors & paper sheet:** Pixel-exact Finder colors (Default, Red, Orange, Yellow, Green, Blue, Purple, Gray) rendered directly via `QLThumbnailGenerator`, a custom Color Wheel, and an optional white paper sheet matching non-empty macOS folders.
- **Apply to Folder… (`⇧⌘A`):** Apply generated multi-resolution icons directly to any folder via the native folder picker, or export 1024 × 1024 PNG and multi-resolution ICNS.
- Native image decoding: PNG, ICNS, JPEG, TIFF, HEIC, GIF, BMP, ICO, WebP and other Image I/O formats supported by your macOS version, plus native SVG/PDF rasterization.
- Original/processed comparison, with Auto / Light / Dark preview backgrounds.
- macOS 26 and macOS 27 presets, plus English and Simplified Chinese localization.

## Requirements

macOS 14 or later. Supports Apple silicon and Intel Macs.

## Installation

Open the release DMG and drag **Icon Shadow** into **Applications**. Launch it from Applications.

## Usage

1. Drop an image or `.app` into the window, or choose **File → Open…** (`⌘O`).
2. Use the default preset or adjust the artwork and shadow in the inspector.
3. Choose **Export PNG…** (`⇧⌘E`) or **Export ICNS…** (`⌘E`) at the bottom of the right-hand panel. Both formats are also available from the File menu.

Click the moon/sun button in the toolbar to switch the preview background directly. Animated images use their first frame and PDFs use their first page. SVG/PDF artwork is rasterized to fit a 1024 px longest edge, preserving its proportions and transparency. Additional codecs, including AVIF and camera RAW, depend on the installed macOS decoders; raster inputs retain the 8192 px per-edge limit. Dropping an app reads its Finder icon without launching or modifying the app.

Export uses the source filename with the selected extension. During slider dragging, a lighter preview keeps updates responsive; releasing the slider restores the full 1024 px preview, and exports always render at 1024 × 1024.

To apply the result, select the exported ICNS in Finder and copy it. Open the target application's **Get Info** window, select the small icon in its upper-left corner, and paste.

Protected system applications may reject custom icons. Icon Shadow exports icon files; it does not modify installed application bundles.

## Presets and existing shadows

The macOS 26 and 27 presets currently share the same exterior-shadow settings, calibrated against exported system icons: 824 px artwork on a 1024 px canvas, black at 25% opacity, a 15 px Gaussian blur and an 8 px downward offset. These settings reproduce a static silhouette and shadow; glass materials and internal lighting remain part of your source artwork. See [rendering research](docs/RenderingResearch.md) for measurements and sources.

If your source already has a shadow, set **Shadow Opacity** to zero to avoid adding another one. To preserve an already finished icon's canvas, also disable **Trim Transparent Edges** and **Fit to Mask**, set scale to 100%, and keep both positions at zero. An existing shadow cannot be separated reliably from flattened artwork. Enlarging a low-resolution source does not recover missing detail.

## Build from source

Requires Xcode 27.1 or later, including Icon Composer support for the layered application icon. No third-party runtime dependencies are required.

Open `IconShadow.xcodeproj`, select **IconShadow → My Mac**, and run with `⌘R`. For a local Release build:

```sh
./scripts/build.sh
open 'build/Icon Shadow.app'
```

Run the rendering and export tests with:

```sh
swift test
```

The Swift package contains the rendering engine and its tests. Use the Xcode project to edit and build the application. The app uses Swift 6, SwiftUI, AppKit, Core Graphics, Core Animation and Core Image, with native in-process ICNS encoding under the macOS App Sandbox.

Developer ID signing, notarization and DMG packaging are documented in [Releasing](docs/Releasing.md). The editable application icon is [Artwork/IconShadow.icon](Artwork/IconShadow.icon).

## Contributing

Issues and pull requests are welcome. For rendering problems, include the input format and dimensions, macOS version, settings, and screenshots of the expected and actual result. Use artwork you have permission to share. Run `swift test` and build the application before submitting code changes.

## Acknowledgments

- [macOSicons Icon Toolkit](https://macosicons.com/editor/toolkit) for the workflow reference.
- [macicon](https://github.com/DarkRader/macicon) for the packaging reference.
- [iccir's macOS icon templates](https://gist.github.com/iccir/053ebec1ad3a53fad3dbfbf76743ea94) for the original rendering measurements.

## License

[MIT](LICENSE).
