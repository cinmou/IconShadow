# Changelog

## 1.4.0 — 2026-11-30

- Add clickable Privacy Policy and Technical Support links to the standard About panel and Help menu, with `Copyright © 2026 Ruhongyi Liu`.
- Default Folder Icon mode to show the populated white paper sheet (`hasFiles = true`) out of the box.
- Remove built-in SF Symbols folder export presets and unused third-party Lucide license so the app bundle contains 100% original artwork and focuses Folder Icon mode on custom images and `.app` bundles.

## 1.3.0 — 2026-11-30

- Fetch native macOS multicolored folders (Default + Red, Orange, Yellow, Green, Blue, Purple, Gray) directly from `IconServices` via `QLThumbnailGenerator`, eliminating color shifts against Finder folders, with a calibrated Linear-sRGB `(Diffuse, Specular)` material shader for the custom Color Wheel.
- Replace manual Embossed thresholding with macOS Vision (`VNGenerateForegroundInstanceMaskRequest`) foreground subject extraction, exposing a smooth Cutout strength slider only for opaque images and `.app` bundles.
- Calibrate Folder App Logo defaults against native iCloud Drive app folders (`47%` / `480 px`, optical center `y = 561.5`) and automatically avoid double-shadowing icons that already carry an exterior shadow (including Icon Shadow's own App Icon exports).
- Persist the last selected mode, preview background, settings, and symbol across launches, add a toolbar Remove Image (`⌘⌫`) button, unify the Emblem menu and 3-section HIG inspector, and support double-clicking any slider header to reset it individually.
- Add `PrivacyInfo.xcprivacy` for Mac App Store readiness.

## 1.2.0 — 2026-11-28

- Add Folder Icon mode: generate custom macOS folder icons from any dropped image, `.app` bundle, or built-in SF Symbol (with search and custom symbol name input).
- Support both full-color App Logo badges and native 3-layer Embossed folder glyphs, including an adjustable Threshold slider that cleanly strips exterior shadows and rounded plate borders from `.app` icons.
- Support System Default, 9 macOS folder color presets (Sky Blue, Blue, Purple, Pink, Red, Orange, Yellow, Green, Graphite), and a custom Color Picker, plus an optional Paper Sheet toggle matching non-empty macOS folders.
- Add one-click Apply to Folder… (`⇧⌘A`) in Folder mode to set multi-resolution icons directly on any user-selected folder inside the App Sandbox.
- Refine the toolbar and inspector following macOS HIG: centered mode switcher, compact icon-only toolbar controls, Auto/Light/Dark preview background cycling, and concise labels.
- Introduce a redesigned mint-teal Liquid Glass `.icon` application icon.

## 1.1.2 — 2026-11-26

- Enable the macOS App Sandbox with user-selected file access and native file drop handling.
- Generate multi-resolution ICNS files directly in memory without invoking `iconutil` or temporary files, with a direct-write fallback for external volumes.
- Fix SVG imports failing when third-party apps override the `.svg` content type, and accept valid `.app` bundles that omit `CFBundlePackageType`.
- Reopen the main window when clicking the Dock icon or opening files while the window is closed.

## 1.1.1 — 2026-11-08

- Present Open and Save panels as asynchronous sheets attached to the editor, avoiding standalone app-modal dialogs that can block the editor while out of view.
- Prevent duplicate file panels and preserve the export source and settings while choosing a destination.

## 1.1.0 — 2026-10-19

- Fix preview labels and empty-state text using incorrect contrast when the canvas background differs from the system appearance.

- Keep source filenames when exporting, without adding a `-shadow` suffix.
- Move Reset to Defaults beside the preset and simplify preview toolbar labels.
- Coalesce preview renders; use a 512 px interactive preview and restore 1024 px after dragging.
- Replace the background menu with a one-click light/dark preview button.
- Place equally styled PNG and ICNS export buttons in a fixed inspector footer.
- Import `.app` bundles using the system's current Finder icon, without launching the app.
- Accept native Image I/O formats beyond PNG/ICNS, and render SVG/PDF through AppKit.
- Use the first frame of animated images and apply embedded image orientation.

## 1.0.1 — 2026-10-19

- Fix finished icons becoming too small or vertically offset when trimming: fit the main artwork instead of including its faint exterior shadow.
- Validate the 824 px body against Affinity and Claude ICNS samples; retain support for fully translucent artwork.

## 1.0.0 — 2026-10-19

Initial release.

- Import PNG and ICNS artwork by drag and drop or file picker.
- Trim transparent edges, preserve aspect ratio and adjust scale/position.
- Apply a continuous-corner mask and configurable alpha-based Gaussian shadow.
- Compare the original and processed icon on light or dark backgrounds.
- Export a 1024 × 1024 PNG or a multi-resolution ICNS.
- Include macOS 26 and macOS 27 presets.
- Support English and Simplified Chinese.
- Add a layered Icon Composer application icon.
