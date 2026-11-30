import Foundation
import AppKit
import CoreGraphics
import CoreImage
import UniformTypeIdentifiers
import QuickLookThumbnailing
import Vision
import Darwin
import os

public enum FolderStyle: String, CaseIterable, Codable, Sendable {
    case appLogo
    case embossed
}

public struct FolderRGB: Equatable, Hashable, Codable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }
}

public enum FolderColorPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case systemDefault
    case skyBlue
    case blue
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case graphite
    case custom

    public var id: String { rawValue }

    /// Native Finder `_kMDItemUserTags` tag specification (`"<Name>\n<Index>"`) rendered directly by `IconServices`
    /// via `QLThumbnailGenerator` on macOS 26+.
    public var finderTagSpec: String? {
        switch self {
        case .graphite: "Gray\n1"
        case .green: "Green\n2"
        case .purple: "Purple\n3"
        case .blue: "Blue\n4"
        case .yellow: "Yellow\n5"
        case .red: "Red\n6"
        case .orange: "Orange\n7"
        case .systemDefault, .skyBlue, .pink, .custom: nil
        }
    }

    /// Measured sRGB front-pocket midtones (`512, 580`) directly sampled from macOS `IconServices` native folders.
    public var targetRGB: FolderRGB? {
        switch self {
        case .systemDefault, .custom: nil
        case .skyBlue: FolderRGB(red: 0.370, green: 0.760, blue: 0.950)  // Legacy Sky Blue (#5EC2F2)
        case .red: FolderRGB(red: 0.957, green: 0.278, blue: 0.271)      // Native Finder Red (#F44745)
        case .orange: FolderRGB(red: 0.961, green: 0.557, blue: 0.235)   // Native Finder Orange (#F58E3C)
        case .yellow: FolderRGB(red: 0.961, green: 0.784, blue: 0.227)   // Native Finder Yellow (#F5C83A)
        case .green: FolderRGB(red: 0.008, green: 0.847, blue: 0.329)    // Native Finder Green (#02D854)
        case .blue: FolderRGB(red: 0.200, green: 0.561, blue: 0.957)     // Native Finder Blue (#338FF4)
        case .purple: FolderRGB(red: 0.867, green: 0.184, blue: 0.961)   // Native Finder Purple (#DD2FF5)
        case .pink: FolderRGB(red: 0.961, green: 0.290, blue: 0.608)     // System Pink (#F54A9B)
        case .graphite: FolderRGB(red: 0.475, green: 0.475, blue: 0.498) // Native Finder Gray (#79797F)
        }
    }
}

public struct FolderSettings: Equatable, Codable, Sendable {
    /// Measured native Apple folder defaults on a 1024 px canvas:
    /// - App Logo (iCloud Drive app folders, e.g. Shortcuts / Pass2U): 480 px (46.88% -> 47%)
    /// - Embossed symbol (Applications / Desktop / Documents / Library): 360–416 px (38%)
    public static func defaultScale(for style: FolderStyle) -> Double {
        switch style {
        case .appLogo: 47
        case .embossed: 38
        }
    }

    public static func defaults(for style: FolderStyle) -> FolderSettings {
        var s = FolderSettings()
        s.style = style
        s.scale = defaultScale(for: style)
        return s
    }

    public var style: FolderStyle = .appLogo
    public var colorPreset: FolderColorPreset = .systemDefault
    public var customColor = FolderRGB(red: 0.16, green: 0.75, blue: 0.72)
    /// Show the white paper sheet peeking out from behind the front pocket (macOS non-empty folder style).
    /// Defaults to `true` so generated folders match standard populated macOS folders out of the box.
    public var hasFiles: Bool = true
    /// Percentage of the 1024 canvas occupied by the artwork's longest edge.
    /// Defaults to 47% (480 px) for App Logo, matching Apple's native iCloud app folder badge ratio.
    public var scale: Double = 47
    public var horizontal: Double = 0
    /// Positive values move artwork down in screen coordinates relative to the style's optical center.
    public var vertical: Double = 0
    /// Embossed cavity & bevel intensity (0...1.5, 1.0 matches native macOS folders).
    public var embossDepth: Double = 1.0
    /// Smart cutout strength for opaque images and `.app` icons in Embossed mode (0...1, default 0.50).
    /// Controls how tightly the extracted Vision/background-removed subject mask is trimmed.
    public var embossThreshold: Double = 0.50
    /// Contact shadow opacity for unshadowed artwork in App Logo mode (0...0.6, default 0.22).
    public var badgeShadowOpacity: Double = 0.22
    /// Clip full-bleed square artwork to macOS continuous corners in App Logo mode.
    public var roundLogoCorners: Bool = false
    public var trimTransparentEdges: Bool = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FolderSettings()
        style = try c.decodeIfPresent(FolderStyle.self, forKey: .style) ?? d.style
        colorPreset = try c.decodeIfPresent(FolderColorPreset.self, forKey: .colorPreset) ?? d.colorPreset
        customColor = try c.decodeIfPresent(FolderRGB.self, forKey: .customColor) ?? d.customColor
        hasFiles = try c.decodeIfPresent(Bool.self, forKey: .hasFiles) ?? d.hasFiles
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? d.scale
        horizontal = try c.decodeIfPresent(Double.self, forKey: .horizontal) ?? d.horizontal
        vertical = try c.decodeIfPresent(Double.self, forKey: .vertical) ?? d.vertical
        embossDepth = try c.decodeIfPresent(Double.self, forKey: .embossDepth) ?? d.embossDepth
        embossThreshold = try c.decodeIfPresent(Double.self, forKey: .embossThreshold) ?? d.embossThreshold
        badgeShadowOpacity = try c.decodeIfPresent(Double.self, forKey: .badgeShadowOpacity) ?? d.badgeShadowOpacity
        roundLogoCorners = try c.decodeIfPresent(Bool.self, forKey: .roundLogoCorners) ?? d.roundLogoCorners
        trimTransparentEdges = try c.decodeIfPresent(Bool.self, forKey: .trimTransparentEdges) ?? d.trimTransparentEdges
    }

    public func resolvedTargetRGB() -> FolderRGB? {
        switch colorPreset {
        case .systemDefault: nil
        case .custom: customColor
        default: colorPreset.targetRGB
        }
    }
}

public struct FolderSymbolPreset: Identifiable, Hashable, Sendable {
    public let name: String
    public let keywords: String
    public var id: String { name }

    public init(_ name: String, _ keywords: String) {
        self.name = name
        self.keywords = keywords
    }
}

public struct FolderBaseMetrics: Sendable {
    /// Native 1024x1024 folder RGBA pixels (premultipliedLast, sRGB) in top-left row order.
    let pixels: [UInt8]
    public let baseImage: CGImage
    /// Opaque body mask covering the entire folder (back flap + front pocket) for clipping internal layers.
    let folderBodyMask: CGImage
    /// Front-pocket alpha mask (opaque only within the front pocket below pocketTopY).
    let frontPocketMask: CGImage
    /// Horizontal opaque bounds of the folder body in 1024 coordinates (e.g. 42...981).
    let bodyMinX: Double
    let bodyMaxX: Double
    /// Top crease Y of the front pocket in top-left 1024 coordinates (e.g. ~270 on macOS 26/27, ~258 on macOS 14/15).
    public let pocketTopY: Double
    /// Bottom edge Y of the front pocket in top-left 1024 coordinates (e.g. ~888 on macOS 26/27, ~882 on macOS 14/15).
    public let pocketBottomY: Double
    /// Optical vertical center for embossed folder symbols in top-left 1024 coordinates (~580 on macOS 26/27, ~551 on macOS 14/15).
    public let opticalCenterY: Double
    /// Optical vertical center for App Logo folder badges in top-left 1024 coordinates (~561.5 on macOS 26/27, matching Apple's iCloud app folders).
    public let appLogoCenterY: Double
    /// Reference front-pocket perceived luminance used for luminance-preserving recoloring.
    let referenceLuminance: Double
}

public enum FolderIconRenderer {
    public static let curatedSymbols: [FolderSymbolPreset] = [
        // Development & Tools
        FolderSymbolPreset("hammer.fill", "dev developer build tools 开发 工具 构建"),
        FolderSymbolPreset("terminal.fill", "code cli shell script 终端 代码 脚本"),
        FolderSymbolPreset("chevron.left.forwardslash.chevron.right", "code source programming 源码 编程"),
        FolderSymbolPreset("cpu.fill", "hardware chip system ai 硬件 芯片 系统"),
        FolderSymbolPreset("gearshape.fill", "settings config system 设置 配置"),
        FolderSymbolPreset("wrench.and.screwdriver.fill", "utilities fix repair 实用 维护"),
        FolderSymbolPreset("shippingbox.fill", "package build release bundle 打包 发布"),
        FolderSymbolPreset("swift", "swift apple xcode ios macos"),
        // Work & Documents
        FolderSymbolPreset("doc.text.fill", "documents notes text files 文档 笔记"),
        FolderSymbolPreset("tray.full.fill", "inbox archive mail 收件箱 归档"),
        FolderSymbolPreset("archivebox.fill", "archive backup zip 归档 备份"),
        FolderSymbolPreset("briefcase.fill", "work business project 工作 项目"),
        FolderSymbolPreset("book.closed.fill", "books reading library 书籍 阅读"),
        FolderSymbolPreset("graduationcap.fill", "study school learning 学习 课程"),
        FolderSymbolPreset("calendar", "schedule date plan 日历 计划"),
        FolderSymbolPreset("checkmark.seal.fill", "done approved verified 完成 审核"),
        // Creative & Media
        FolderSymbolPreset("paintbrush.pointed.fill", "design art creative 设计 绘画"),
        FolderSymbolPreset("photo.fill.on.rectangle.fill", "photos images pictures 照片 图片 素材"),
        FolderSymbolPreset("camera.fill", "photography raw shoot 摄影 相机"),
        FolderSymbolPreset("film.fill", "video movies cinema 视频 电影 剪辑"),
        FolderSymbolPreset("music.note", "audio songs sound 音乐 音频"),
        FolderSymbolPreset("headphones", "podcast audio music 播客 耳机"),
        FolderSymbolPreset("sparkles", "ai magic favorite 精选 灵感"),
        FolderSymbolPreset("wand.and.stars", "effects edit retouch 特效 修图"),
        // Apps, Games & Lifestyle
        FolderSymbolPreset("square.grid.2x2.fill", "apps applications 软件 应用"),
        FolderSymbolPreset("gamecontroller.fill", "games gaming play 游戏 娱乐"),
        FolderSymbolPreset("cube.fill", "3d model blender assets 模型 立体"),
        FolderSymbolPreset("globe", "web internet network 网页 网络"),
        FolderSymbolPreset("cloud.fill", "icloud sync drive 云盘 同步"),
        FolderSymbolPreset("arrow.down.circle.fill", "downloads transfer 下载 传输"),
        FolderSymbolPreset("externaldrive.fill", "disk storage drive 硬盘 存储"),
        FolderSymbolPreset("lock.fill", "private secret vault 隐私 加密"),
        // Personal & Misc
        FolderSymbolPreset("star.fill", "favorites starred 收藏 星标"),
        FolderSymbolPreset("heart.fill", "personal love likes 喜欢 个人"),
        FolderSymbolPreset("bookmark.fill", "bookmarks reading 书签"),
        FolderSymbolPreset("tag.fill", "tags labels category 标签 分类"),
        FolderSymbolPreset("house.fill", "home personal 家庭 个人"),
        FolderSymbolPreset("airplane", "travel trip flight 旅行 照片"),
        FolderSymbolPreset("cart.fill", "shopping receipts 购物 账单"),
        FolderSymbolPreset("creditcard.fill", "finance bills money 财务 账单"),
    ]

    private struct IntrinsicFolderMaterial: Sendable {
        let shadowSourcePixels: [UInt8]
        let diffuse: [Float]
        let specular: [Float]
        let bodyWeight: [Float]
    }

    private static let srgbToLinearLUT: [Float] = (0..<256).map { i in
        let c = Double(i) / 255.0
        let lin = c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        return Float(lin)
    }

    private static func srgbScalarToLinear(_ c: Double) -> Float {
        let clamped = min(1.0, max(0.0, c))
        let lin = clamped <= 0.04045 ? (clamped / 12.92) : pow((clamped + 0.055) / 1.055, 2.4)
        return Float(lin)
    }

    private static func linearToSRGBScalar(_ lin: Float) -> Float {
        let clamped = min(1.0, max(0.0, lin))
        return clamped <= 0.0031308 ? (12.92 * clamped) : (1.055 * pow(clamped, 1.0 / 2.4) - 0.055)
    }

    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedBase: FolderBaseMetrics?
    private nonisolated(unsafe) static var nativePresetCache: [FolderColorPreset: (image: CGImage, pixels: [UInt8])] = [:]
    private nonisolated(unsafe) static var cachedMaterial: IntrinsicFolderMaterial?
    private nonisolated(unsafe) static var tintedBaseCache: [FolderRGB: CGImage] = [:]

    /// Rasterizes the host system's native folder icon at 1024x1024 in Aqua appearance.
    /// Must be called on MainActor the first time; subsequent calls reuse the cached metrics.
    @MainActor
    public static func prepareSystemFolderBase() throws -> FolderBaseMetrics {
        cacheLock.lock()
        if let existing = cachedBase {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()

        let folderImage = NSWorkspace.shared.icon(for: .folder)
        var pixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let image: CGImage = try pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: 1024,
                height: 1024,
                bitsPerComponent: 8,
                bytesPerRow: 1024 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { throw IconError.renderingFailed }
            ctx.interpolationQuality = .high
            let draw = {
                NSGraphicsContext.saveGraphicsState()
                let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
                gc.imageInterpolation = .high
                NSGraphicsContext.current = gc
                folderImage.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
                NSGraphicsContext.restoreGraphicsState()
            }
            if let aqua = NSAppearance(named: .aqua) {
                aqua.performAsCurrentDrawingAppearance(draw)
            } else {
                draw()
            }
            guard let cg = ctx.makeImage() else { throw IconError.renderingFailed }
            return cg
        }

        let metrics = try buildMetrics(from: pixels, image: image)
        cacheLock.lock()
        cachedBase = metrics
        cacheLock.unlock()
        return metrics
    }

    /// Loads any system SF Symbol cleanly rasterized at 1024px longest edge.
    @MainActor
    public static func loadSymbol(_ symbolName: String, weight: NSFont.Weight = .medium) throws -> IconSource {
        let trimmed = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let base = NSImage(systemSymbolName: trimmed, accessibilityDescription: nil)
        else { throw IconError.invalidImage }
        let config = NSImage.SymbolConfiguration(pointSize: 512, weight: weight)
            .applying(.init(hierarchicalColor: .black))
        let symbol = base.withSymbolConfiguration(config) ?? base
        let natural = symbol.size
        guard natural.width.isFinite, natural.height.isFinite, natural.width > 0, natural.height > 0 else {
            throw IconError.invalidImage
        }
        let factor = 1024 / max(natural.width, natural.height)
        let width = max(1, Int((natural.width * factor).rounded()))
        let height = max(1, Int((natural.height * factor).rounded()))
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { throw IconError.renderingFailed }
        ctx.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        gc.imageInterpolation = .high
        NSGraphicsContext.current = gc
        symbol.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = ctx.makeImage() else { throw IconError.renderingFailed }
        return try IconSource(image: cg)
    }

    @MainActor
    public static func isValidSymbol(_ symbolName: String) -> Bool {
        let trimmed = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return NSImage(systemSymbolName: trimmed, accessibilityDescription: nil) != nil
    }

    /// Builds geometric measurements & front-pocket clipping mask from the rasterized native folder.
    static func buildMetrics(from pixels: [UInt8], image: CGImage) throws -> FolderBaseMetrics {
        var firstOpaqueY = 200
        var lastOpaqueY = 888
        var foundFirst = false
        for y in 120..<960 {
            let a = pixels[(y * 1024 + 512) * 4 + 3]
            if a > 180 {
                if !foundFirst { firstOpaqueY = y; foundFirst = true }
                lastOpaqueY = y
            }
        }

        // Detect the front-pocket top crease at x=512:
        // - macOS 26/27 (Liquid Glass): back interior is darker than the front top glass rim (sharp positive luminance jump around y=268).
        // - macOS 14/15 (Big Sur-Sequoia): back flap is lighter than front face (sharp negative luminance drop around y=258).
        var bestJumpY = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? 270 : 258
        var bestJumpScore = 0.0
        let scanStart = max(firstOpaqueY + 18, 225)
        let scanEnd = min(lastOpaqueY - 200, 320)
        if scanStart < scanEnd {
            for y in scanStart..<scanEnd {
                let lPrev = luminance(pixels, x: 512, y: y - 3)
                let lCurr = luminance(pixels, x: 512, y: y + 3)
                let score = abs(lCurr - lPrev)
                if score > bestJumpScore {
                    bestJumpScore = score
                    bestJumpY = y
                }
            }
        }
        let pocketTopY = Double(bestJumpScore > 0.05 ? bestJumpY : (ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? 270 : 258))
        let pocketBottomY = Double(lastOpaqueY)

        // Calibrated optical centers measured against native Apple folders:
        // - Embossed symbols (Applications / Desktop / Documents / Library): macOS 26/27 -> 580.0; macOS 14/15 -> 551.0
        // - App Logo badges (iCloud Drive app folders, e.g. Shortcuts / Pass2U): macOS 26/27 -> 561.5 (~47.2% down the front pocket)
        let opticalCenterY: Double
        let appLogoCenterY: Double
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 {
            opticalCenterY = (pocketTopY + pocketBottomY) / 2.0 + 1.0
            appLogoCenterY = pocketTopY + (pocketBottomY - pocketTopY) * 0.472
        } else {
            opticalCenterY = (pocketTopY + pocketBottomY) / 2.0 - 19.0
            appLogoCenterY = pocketTopY + (pocketBottomY - pocketTopY) * 0.472
        }

        // Sample front-pocket reference luminance across the central interior (safe from rim & shadows).
        var lumSum = 0.0
        var lumCount = 0
        let sampleTop = Int(pocketTopY) + 90
        let sampleBottom = Int(pocketBottomY) - 90
        if sampleTop < sampleBottom {
            for y in stride(from: sampleTop, to: sampleBottom, by: 16) {
                for x in stride(from: 220, to: 804, by: 16) {
                    let i = (y * 1024 + x) * 4
                    if pixels[i + 3] > 250 {
                        lumSum += luminance(pixels, x: x, y: y)
                        lumCount += 1
                    }
                }
            }
        }
        let refLum = lumCount > 0 ? lumSum / Double(lumCount) : 0.68

        // Measure horizontal body bounds around mid-pocket height.
        var bodyMinX = 42
        var bodyMaxX = 981
        let midRow = Int((pocketTopY + pocketBottomY) / 2.0)
        for x in 0..<1024 where pixels[(midRow * 1024 + x) * 4 + 3] > 180 {
            bodyMinX = x; break
        }
        for x in stride(from: 1023, through: 0, by: -1) where pixels[(midRow * 1024 + x) * 4 + 3] > 180 {
            bodyMaxX = x; break
        }

        // Build full folder body mask & front-pocket clipping mask.
        var bodyMaskPixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        var maskPixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let clipStart = Int(pocketTopY) + 8
        for y in 0..<1024 {
            let verticalFactor: Double
            if y < clipStart {
                verticalFactor = 0
            } else if y < clipStart + 8 {
                verticalFactor = Double(y - clipStart) / 8.0
            } else {
                verticalFactor = 1
            }
            for x in 0..<1024 {
                let i = (y * 1024 + x) * 4
                let a = pixels[i + 3]
                if a > 200 {
                    let edgeAlpha = min(1.0, Double(a - 200) / 55.0)
                    let bm = UInt8((edgeAlpha * 255.0).rounded())
                    bodyMaskPixels[i] = bm
                    bodyMaskPixels[i + 1] = bm
                    bodyMaskPixels[i + 2] = bm
                    bodyMaskPixels[i + 3] = bm
                    if verticalFactor > 0 {
                        let m = UInt8((verticalFactor * edgeAlpha * 255.0).rounded())
                        maskPixels[i] = m
                        maskPixels[i + 1] = m
                        maskPixels[i + 2] = m
                        maskPixels[i + 3] = m
                    }
                }
            }
        }
        let bodyMask: CGImage = try bodyMaskPixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: 1024,
                height: 1024,
                bitsPerComponent: 8,
                bytesPerRow: 1024 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ), let cg = ctx.makeImage() else { throw IconError.renderingFailed }
            return cg
        }
        let frontMask: CGImage = try maskPixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: 1024,
                height: 1024,
                bitsPerComponent: 8,
                bytesPerRow: 1024 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ), let cg = ctx.makeImage() else { throw IconError.renderingFailed }
            return cg
        }

        return FolderBaseMetrics(
            pixels: pixels,
            baseImage: image,
            folderBodyMask: bodyMask,
            frontPocketMask: frontMask,
            bodyMinX: Double(bodyMinX),
            bodyMaxX: Double(bodyMaxX),
            pocketTopY: pocketTopY,
            pocketBottomY: pocketBottomY,
            opticalCenterY: opticalCenterY,
            appLogoCenterY: appLogoCenterY,
            referenceLuminance: refLum
        )
    }

    private static func luminance(_ pixels: [UInt8], x: Int, y: Int) -> Double {
        let i = (y * 1024 + x) * 4
        let a = Double(pixels[i + 3]) / 255.0
        guard a > 0.001 else { return 0 }
        let r = min(1.0, Double(pixels[i]) / 255.0 / a)
        let g = min(1.0, Double(pixels[i + 1]) / 255.0 / a)
        let b = min(1.0, Double(pixels[i + 2]) / 255.0 / a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Fetches a 100% genuine macOS folder icon rendered directly by Apple's `IconServices` via `QLThumbnailGenerator`
    /// for `.systemDefault` and the 7 native Finder tag presets (`Red`, `Orange`, `Yellow`, `Green`, `Blue`, `Purple`, `Gray`).
    private static func nativeQLFolder(for preset: FolderColorPreset) -> (image: CGImage, pixels: [UInt8])? {
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 else { return nil }
        guard preset == .systemDefault || preset.finderTagSpec != nil else { return nil }

        cacheLock.lock()
        if let cached = nativePresetCache[preset] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("IconShadow-QLFolder-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? fm.removeItem(at: tempDir) }

        if let tagSpec = preset.finderTagSpec,
           let plist = try? PropertyListSerialization.data(fromPropertyList: [tagSpec], format: .binary, options: 0) {
            plist.withUnsafeBytes { rawBuf in
                _ = setxattr(tempDir.path, "com.apple.metadata:_kMDItemUserTags", rawBuf.baseAddress, plist.count, 0, 0)
            }
        }

        final class Box: @unchecked Sendable { var cgImage: CGImage? }
        let box = Box()
        let sem = DispatchSemaphore(value: 0)
        let request = QLThumbnailGenerator.Request(
            fileAt: tempDir,
            size: CGSize(width: 512, height: 512),
            scale: 2.0,
            representationTypes: .icon
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
            box.cgImage = rep?.cgImage
            sem.signal()
        }
        guard sem.wait(timeout: .now() + 2.5) == .success, let rawCG = box.cgImage else {
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let normalized: CGImage? = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: 1024,
                height: 1024,
                bitsPerComponent: 8,
                bytesPerRow: 1024 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(rawCG, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
            return ctx.makeImage()
        }
        guard let finalImage = normalized else { return nil }

        let entry = (image: finalImage, pixels: pixels)
        cacheLock.lock()
        nativePresetCache[preset] = entry
        cacheLock.unlock()
        return entry
    }

    /// Resolves the exact base folder image for `settings`:
    /// - `.systemDefault` & the 7 native Finder tag presets come straight from `QLThumbnailGenerator` (`IconServices`) on macOS 26+.
    /// - `.custom` (Color Wheel) uses the calibrated Linear-sRGB `(Diffuse, Specular)` material shader.
    public static func folderBaseImage(metrics: FolderBaseMetrics, settings: FolderSettings) throws -> CGImage {
        if settings.colorPreset == .systemDefault {
            return nativeQLFolder(for: .systemDefault)?.image ?? metrics.baseImage
        }
        if settings.colorPreset.finderTagSpec != nil,
           let native = nativeQLFolder(for: settings.colorPreset) {
            return native.image
        }
        return try tintedFolderBase(metrics: metrics, target: settings.resolvedTargetRGB())
    }

    private static func buildIntrinsicMaterial(metrics: FolderBaseMetrics) -> IntrinsicFolderMaterial {
        cacheLock.lock()
        if let existing = cachedMaterial {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()

        let pixelCount = 1024 * 1024
        var diffuse = [Float](repeating: 0, count: pixelCount)
        var specular = [Float](repeating: 0, count: pixelCount)
        var bodyWeight = [Float](repeating: 0, count: pixelCount)

        // On macOS 26+, solve exact per-pixel (Diffuse, Specular) in Linear sRGB from native Green(2) & Gray(1),
        // making custom color shading immune to any global Folder Color set in System Settings.
        if let green = nativeQLFolder(for: .green)?.pixels,
           let gray = nativeQLFolder(for: .graphite)?.pixels {
            var grayMidSum: Float = 0
            var greenRedMidSum: Float = 0
            var sampleCount: Float = 0
            for y in stride(from: 548, through: 612, by: 8) {
                for x in stride(from: 464, through: 560, by: 8) {
                    let i = (y * 1024 + x) * 4
                    let ga = Float(gray[i + 3]) / 255.0
                    let gra = Float(green[i + 3]) / 255.0
                    if ga > 0.98, gra > 0.98 {
                        let unpremGrayG = min(255, Int((Float(gray[i + 1]) / ga).rounded()))
                        let unpremGreenR = min(255, Int((Float(green[i]) / gra).rounded()))
                        grayMidSum += srgbToLinearLUT[unpremGrayG]
                        greenRedMidSum += srgbToLinearLUT[unpremGreenR]
                        sampleCount += 1
                    }
                }
            }
            let grayBaseLin = max(0.05, sampleCount > 0 ? (grayMidSum / sampleCount) : 0.192)
            let greenBaseRedLin = sampleCount > 0 ? (greenRedMidSum / sampleCount) : 0.0006

            for p in 0..<pixelCount {
                let i = p * 4
                let aByte = gray[i + 3]
                if aByte == 0 { continue }
                let a = Float(aByte) / 255.0
                let grR = min(1.0, Float(gray[i]) / 255.0 / a)
                let grG = min(1.0, Float(gray[i + 1]) / 255.0 / a)
                let grB = min(1.0, Float(gray[i + 2]) / 255.0 / a)
                let maxC = max(grR, max(grG, grB))
                if maxC <= 0.05 { continue }
                bodyWeight[p] = min(1.0, (maxC - 0.05) / 0.12)

                let gaGreen = max(a, Float(green[i + 3]) / 255.0)
                let greenRIdx = min(255, max(0, Int((Float(green[i]) / max(0.001, gaGreen)).rounded())))
                let grayGIdx = min(255, max(0, Int((grG * 255.0).rounded())))

                let s = max(0, srgbToLinearLUT[greenRIdx] - greenBaseRedLin)
                let d = max(0, (srgbToLinearLUT[grayGIdx] - s) / grayBaseLin)
                specular[p] = s
                diffuse[p] = d
            }

            let material = IntrinsicFolderMaterial(
                shadowSourcePixels: gray,
                diffuse: diffuse,
                specular: specular,
                bodyWeight: bodyWeight
            )
            cacheLock.lock()
            cachedMaterial = material
            cacheLock.unlock()
            return material
        }

        // Fallback for macOS 14/15: derive linear-light (Diffuse, Specular) from metrics.pixels.
        let src = metrics.pixels
        let refLin = max(0.08, srgbScalarToLinear(metrics.referenceLuminance))
        for p in 0..<pixelCount {
            let i = p * 4
            let aByte = src[i + 3]
            if aByte == 0 { continue }
            let a = Float(aByte) / 255.0
            let r = min(1.0, Float(src[i]) / 255.0 / a)
            let g = min(1.0, Float(src[i + 1]) / 255.0 / a)
            let b = min(1.0, Float(src[i + 2]) / 255.0 / a)
            let maxC = max(r, max(g, b))
            if maxC <= 0.05 { continue }
            bodyWeight[p] = min(1.0, (maxC - 0.05) / 0.12)
            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let lumLin = srgbScalarToLinear(Double(lum))
            if lumLin <= refLin {
                diffuse[p] = lumLin / refLin
                specular[p] = 0
            } else {
                diffuse[p] = 1.0
                specular[p] = min(0.65, (lumLin - refLin) * 0.75)
            }
        }
        let material = IntrinsicFolderMaterial(
            shadowSourcePixels: src,
            diffuse: diffuse,
            specular: specular,
            bodyWeight: bodyWeight
        )
        cacheLock.lock()
        cachedMaterial = material
        cacheLock.unlock()
        return material
    }

    /// Recolors the folder into an arbitrary custom `FolderRGB` using Apple's Linear-sRGB `(Diffuse, Specular)` shading model.
    public static func tintedFolderBase(metrics: FolderBaseMetrics, target: FolderRGB?) throws -> CGImage {
        guard let target else { return metrics.baseImage }

        cacheLock.lock()
        if let cached = tintedBaseCache[target] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let mat = buildIntrinsicMaterial(metrics: metrics)
        let shadowSrc = mat.shadowSourcePixels
        var dst = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let tLinR = srgbScalarToLinear(target.red)
        let tLinG = srgbScalarToLinear(target.green)
        let tLinB = srgbScalarToLinear(target.blue)

        let pixelCount = 1024 * 1024
        for p in 0..<pixelCount {
            let idx = p * 4
            let aByte = shadowSrc[idx + 3]
            if aByte == 0 { continue }
            let w = mat.bodyWeight[p]
            if w <= 0 {
                dst[idx] = shadowSrc[idx]
                dst[idx + 1] = shadowSrc[idx + 1]
                dst[idx + 2] = shadowSrc[idx + 2]
                dst[idx + 3] = aByte
                continue
            }

            let a = Float(aByte) / 255.0
            let d = mat.diffuse[p]
            let s = mat.specular[p]
            let outR = linearToSRGBScalar(min(1.0, tLinR * d + s))
            let outG = linearToSRGBScalar(min(1.0, tLinG * d + s))
            let outB = linearToSRGBScalar(min(1.0, tLinB * d + s))

            if w >= 1.0 {
                dst[idx] = UInt8(min(255.0, max(0.0, (outR * a * 255.0).rounded())))
                dst[idx + 1] = UInt8(min(255.0, max(0.0, (outG * a * 255.0).rounded())))
                dst[idx + 2] = UInt8(min(255.0, max(0.0, (outB * a * 255.0).rounded())))
                dst[idx + 3] = aByte
            } else {
                let baseR = min(1.0, Float(shadowSrc[idx]) / 255.0 / a)
                let baseG = min(1.0, Float(shadowSrc[idx + 1]) / 255.0 / a)
                let baseB = min(1.0, Float(shadowSrc[idx + 2]) / 255.0 / a)
                let finalR = baseR * (1.0 - w) + outR * w
                let finalG = baseG * (1.0 - w) + outG * w
                let finalB = baseB * (1.0 - w) + outB * w
                dst[idx] = UInt8(min(255.0, max(0.0, (finalR * a * 255.0).rounded())))
                dst[idx + 1] = UInt8(min(255.0, max(0.0, (finalG * a * 255.0).rounded())))
                dst[idx + 2] = UInt8(min(255.0, max(0.0, (finalB * a * 255.0).rounded())))
                dst[idx + 3] = aByte
            }
        }

        let tinted: CGImage = try dst.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: 1024,
                height: 1024,
                bitsPerComponent: 8,
                bytesPerRow: 1024 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ), let cg = ctx.makeImage() else { throw IconError.renderingFailed }
            return cg
        }

        cacheLock.lock()
        if tintedBaseCache.count > 24 { tintedBaseCache.removeAll() }
        tintedBaseCache[target] = tinted
        cacheLock.unlock()
        return tinted
    }

    /// Renders a custom folder icon (either empty tinted folder, App Logo badge, or native 3-layer Embossed glyph).
    public static func render(
        source: IconSource?,
        base: FolderBaseMetrics,
        settings: FolderSettings,
        size: Int = 1024
    ) throws -> CGImage {
        guard size > 0, size <= 4096 else { throw IconError.renderingFailed }
        let folderImage = try folderBaseImage(metrics: base, settings: settings)
        let ctx = try IconRenderer.context(size)
        let ratio = Double(size) / 1024.0
        ctx.scaleBy(x: ratio, y: ratio)
        let fullRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        ctx.draw(folderImage, in: fullRect)

        if settings.hasFiles {
            try drawPaperSheet(base: base, folderImage: folderImage, size: size, ratio: ratio, into: ctx)
        }

        guard let source else {
            guard let result = ctx.makeImage() else { throw IconError.renderingFailed }
            return result
        }

        // Convert style-specific optical center Y from top-left screen coordinates to Core Graphics bottom-left coordinates.
        let centerX = 512.0 + settings.horizontal
        let styleCenterY = settings.style == .appLogo ? base.appLogoCenterY : base.opticalCenterY
        let centerY = (1024.0 - styleCenterY) - settings.vertical

        let bounds = settings.trimTransparentEdges
            ? source.artworkBounds
            : CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let targetEdge = 1024.0 * settings.scale / 100.0
        let factor = targetEdge / max(bounds.width, bounds.height)
        let contentW = bounds.width * factor
        let contentH = bounds.height * factor
        let contentRect = CGRect(
            x: centerX - contentW / 2.0,
            y: centerY - contentH / 2.0,
            width: contentW,
            height: contentH
        )
        let artworkRect = CGRect(
            x: contentRect.minX - bounds.minX * factor,
            y: contentRect.minY - bounds.minY * factor,
            width: Double(source.width) * factor,
            height: Double(source.height) * factor
        )

        switch settings.style {
        case .appLogo:
            try drawAppLogo(
                source: source,
                contentRect: contentRect,
                artworkRect: artworkRect,
                settings: settings,
                size: size,
                ratio: ratio,
                into: ctx
            )
        case .embossed:
            try drawEmbossed(
                source: source,
                base: base,
                centerX: centerX,
                centerY: centerY,
                targetEdge: targetEdge,
                settings: settings,
                size: size,
                ratio: ratio,
                into: ctx
            )
        }

        guard let result = ctx.makeImage() else { throw IconError.renderingFailed }
        return result
    }

    /// Draws the crisp white paper sheet tucked behind the front pocket (calibrated from Apple's
    /// FolderComponent_PaperSheet: inset 31 px from folder sides, peeking 37 px above the front pocket,
    /// 30 px continuous top corners, tucked seamlessly behind the 64 px continuous front-flap shoulders).
    private static func drawPaperSheet(
        base: FolderBaseMetrics,
        folderImage: CGImage,
        size: Int,
        ratio: Double,
        into ctx: CGContext
    ) throws {
        let fullRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let inset = 31.0
        let paperMinX = base.bodyMinX + inset
        let paperWidth = max(100.0, (base.bodyMaxX - base.bodyMinX + 1.0) - inset * 2.0)
        // Measured native PaperSheet peeks 37 px above the front pocket top crease (y = 232 vs 269).
        let peekHeight = 37.0
        let paperTopYTopLeft = max(base.pocketTopY - peekHeight, 160.0)
        let paperHeight = peekHeight + 90.0
        // Convert top-left rect to Core Graphics bottom-left rect.
        let paperRectCG = CGRect(
            x: paperMinX,
            y: 1024.0 - (paperTopYTopLeft + paperHeight),
            width: paperWidth,
            height: paperHeight
        )
        let paperCornerFraction = 30.0 / paperWidth
        let paperMask = try IconRenderer.maskImage(in: paperRectCG, size: size, cornerRadiusFraction: paperCornerFraction)

        // Render the paper layer (soft top shadow onto back flap + crisp white sheet with subtle pocket-lip shading).
        let paperCtx = try IconRenderer.context(size)
        paperCtx.scaleBy(x: ratio, y: ratio)

        // Subtle shadow cast by the paper onto the dark back flap interior.
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        let shadowCI = CIImage(cgImage: paperMask)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.14),
            ])
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 5.0 * ratio])
            .transformed(by: CGAffineTransform(translationX: 0, y: 1.5 * ratio))
        if let shadowCG = IconRenderer.ciContext.createCGImage(shadowCI, from: CGRect(x: 0, y: 0, width: size, height: size)) {
            paperCtx.draw(shadowCG, in: fullRect)
        }

        // Crisp white paper body with very gentle top-to-crease shading so it looks tactile, not flat.
        paperCtx.saveGState()
        paperCtx.clip(to: fullRect, mask: paperMask)
        let colors = [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.965, green: 0.972, blue: 0.982, alpha: 1.0),
        ] as CFArray
        if let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: colors,
            locations: [0.0, 1.0]
        ) {
            let topCG = 1024.0 - paperTopYTopLeft
            let creaseCG = 1024.0 - base.pocketTopY
            paperCtx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 512, y: topCG),
                end: CGPoint(x: 512, y: creaseCG),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        } else {
            paperCtx.setFillColor(CGColor(gray: 1, alpha: 1))
            paperCtx.fill(paperRectCG)
        }
        paperCtx.restoreGState()

        guard let paperImage = paperCtx.makeImage() else { throw IconError.renderingFailed }

        // Build exact FrontFlap continuous-rounded-rect mask (x = bodyMinX..bodyMaxX, y = pocketTopY..pocketBottomY, r = 64 px)
        // so Apple's real FrontFlap (including its glossy glass rim & 64 px rounded shoulders) sits cleanly ON TOP of the paper.
        let frontWidth = base.bodyMaxX - base.bodyMinX + 1.0
        let frontHeight = base.pocketBottomY - base.pocketTopY + 1.0
        let frontRectCG = CGRect(
            x: base.bodyMinX,
            y: 1024.0 - base.pocketBottomY - 1.0,
            width: frontWidth,
            height: frontHeight
        )
        let frontFlapMask = try IconRenderer.maskImage(
            in: frontRectCG,
            size: size,
            cornerRadiusFraction: 64.0 / max(frontWidth, 1.0)
        )

        // Composite: clip paper strictly inside folder silhouette, then re-draw the real FrontFlap over the lower portion.
        ctx.saveGState()
        ctx.clip(to: fullRect, mask: base.folderBodyMask)
        ctx.draw(paperImage, in: fullRect)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.clip(to: fullRect, mask: frontFlapMask)
        ctx.draw(folderImage, in: fullRect)
        ctx.restoreGState()
    }

    private static func drawAppLogo(
        source: IconSource,
        contentRect: CGRect,
        artworkRect: CGRect,
        settings: FolderSettings,
        size: Int,
        ratio: Double,
        into ctx: CGContext
    ) throws {
        let fullRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let layerCtx = try IconRenderer.context(size)
        layerCtx.scaleBy(x: ratio, y: ratio)
        if settings.roundLogoCorners {
            let side = max(contentRect.width, contentRect.height)
            let tile = CGRect(
                x: contentRect.midX - side / 2.0,
                y: contentRect.midY - side / 2.0,
                width: side,
                height: side
            )
            let mask = try IconRenderer.maskImage(in: tile, size: size)
            layerCtx.clip(to: fullRect, mask: mask)
        }
        layerCtx.draw(source.image, in: artworkRect)
        guard let logoLayer = layerCtx.makeImage() else { throw IconError.renderingFailed }

        // Skip adding a synthetic contact shadow when the source icon already carries a baked-in exterior
        // drop shadow (such as native `.app` icons or Icon Shadow's own App Icon exports) and is not clipped
        // by `roundLogoCorners`, avoiding a heavy double-shadow halo.
        let needsSyntheticShadow = !source.hasExteriorShadow || settings.roundLogoCorners
        if needsSyntheticShadow, settings.badgeShadowOpacity > 0 {
            let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
            var shadow = CIImage(cgImage: logoLayer).applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: settings.badgeShadowOpacity),
            ])
            shadow = shadow.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 9.0 * ratio])
            shadow = shadow.transformed(by: CGAffineTransform(translationX: 0, y: -5.0 * ratio))
            guard let shadowCG = IconRenderer.ciContext.createCGImage(
                shadow,
                from: CGRect(x: 0, y: 0, width: size, height: size)
            ) else { throw IconError.renderingFailed }
            ctx.draw(shadowCG, in: fullRect)
        }
        ctx.draw(logoLayer, in: fullRect)
    }

    /// Calibrated 3-layer native macOS folder emboss shader:
    /// 1. Interior cavity multiply fill (~15% black * depth) preserving underlying folder gradient & tint
    /// 2. Top inner shadow (1.5 px downward, 1.5 px blur, ~8% black * depth, clipped inside glyph)
    /// 3. Bottom rim bevel highlight (2.0 px downward, 2.0 px blur, ~25% white * depth, clipped outside glyph)
    /// All layers are strictly clipped to the folder's front-pocket silhouette.
    private static func drawEmbossed(
        source: IconSource,
        base: FolderBaseMetrics,
        centerX: Double,
        centerY: Double,
        targetEdge: Double,
        settings: FolderSettings,
        size: Int,
        ratio: Double,
        into ctx: CGContext
    ) throws {
        guard settings.embossDepth > 0 else { return }
        let fullRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let extent = CGRect(x: 0, y: 0, width: size, height: size)

        // Extract clean silhouette mask with exterior shadow removal and per-row background keying for opaque tiles.
        let maskSource = try embossSilhouette(from: source, threshold: settings.embossThreshold)

        // Re-measure extracted silhouette bounds when trimming is enabled so inner glyphs extracted from
        // padded .app plates fill the folder front pocket cleanly at the chosen scale.
        let effectiveBounds: CGRect
        if settings.trimTransparentEdges,
           let extracted = try? IconRenderer.alphaBounds(maskSource, threshold: 48) {
            effectiveBounds = extracted
        } else if settings.trimTransparentEdges {
            effectiveBounds = source.artworkBounds
        } else {
            effectiveBounds = CGRect(x: 0, y: 0, width: maskSource.width, height: maskSource.height)
        }
        let factor = targetEdge / max(effectiveBounds.width, effectiveBounds.height)
        let contentW = effectiveBounds.width * factor
        let contentH = effectiveBounds.height * factor
        let contentRect = CGRect(
            x: centerX - contentW / 2.0,
            y: centerY - contentH / 2.0,
            width: contentW,
            height: contentH
        )
        let artworkRect = CGRect(
            x: contentRect.minX - effectiveBounds.minX * factor,
            y: contentRect.minY - effectiveBounds.minY * factor,
            width: Double(maskSource.width) * factor,
            height: Double(maskSource.height) * factor
        )

        let glyphCtx = try IconRenderer.context(size)
        glyphCtx.scaleBy(x: ratio, y: ratio)
        glyphCtx.draw(maskSource, in: artworkRect)
        guard let glyphMask = glyphCtx.makeImage() else { throw IconError.renderingFailed }

        let glyphCI = CIImage(cgImage: glyphMask)
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        let one = CIVector(x: 1, y: 1, z: 1, w: 0)
        let depth = settings.embossDepth

        // Clip all embossed effects cleanly inside the folder's front pocket.
        ctx.saveGState()
        ctx.clip(to: fullRect, mask: base.frontPocketMask)

        // Layer 1: Interior cavity darkening (measured native ratio = 0.85 -> 15% black multiply).
        let cavityAlpha = min(0.55, 0.15 * depth)
        let cavityCI = glyphCI.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: cavityAlpha),
        ])
        if let cavityCG = IconRenderer.ciContext.createCGImage(cavityCI, from: extent) {
            ctx.saveGState()
            ctx.setBlendMode(.multiply)
            ctx.draw(cavityCG, in: fullRect)
            ctx.restoreGState()
        }

        // Layer 2: Top inner shadow (inverted alpha shifted downward 1.5 px, blurred 1.5 px, clipped inside glyph).
        let invertedAlpha = glyphCI.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: -1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ]).cropped(to: extent)
        let innerBlur = invertedAlpha
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.5 * ratio])
            .transformed(by: CGAffineTransform(translationX: 0, y: -1.5 * ratio))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: min(0.45, 0.12 * depth)),
            ])
            .cropped(to: extent)
        if let innerCG = IconRenderer.ciContext.createCGImage(innerBlur, from: extent) {
            ctx.saveGState()
            ctx.clip(to: fullRect, mask: glyphMask)
            ctx.setBlendMode(.multiply)
            ctx.draw(innerCG, in: fullRect)
            ctx.restoreGState()
        }

        // Layer 3: Bottom outer bevel highlight (glyph alpha shifted downward 2.0 px, blurred 2.0 px,
        // punched out by original glyph so it illuminates ONLY the bottom outer rim).
        let shiftedWhite = glyphCI
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 2.0 * ratio])
            .transformed(by: CGAffineTransform(translationX: 0, y: -2.0 * ratio))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: min(0.60, 0.28 * depth)),
                "inputBiasVector": one,
            ])
            .cropped(to: extent)
        let rimHighlight = shiftedWhite.applyingFilter("CISourceOutCompositing", parameters: [
            kCIInputBackgroundImageKey: glyphCI,
        ]).cropped(to: extent)
        if let rimCG = IconRenderer.ciContext.createCGImage(rimHighlight, from: extent) {
            ctx.draw(rimCG, in: fullRect)
        }

        ctx.restoreGState()
    }

    private struct EmbossScoreMap: Sendable {
        let width: Int
        let height: Int
        /// Continuous foreground confidence per pixel in top-left order (0 = background, 255 = subject).
        let scores: [UInt8]
        let usedVision: Bool
    }

    private struct ScoreCacheKey: Hashable, Sendable {
        let imageID: ObjectIdentifier
        let width: Int
        let height: Int
        let fingerprint: UInt64
    }

    private static let scoreCache = OSAllocatedUnfairLock(initialState: [(key: ScoreCacheKey, map: EmbossScoreMap)]())

    /// Returns a clean alpha silhouette for embossing controlled by `threshold` (0...1, default 0.50).
    /// - Transparent artwork / SVGs / SF Symbols: automatically strips faint exterior drop shadows while keeping crisp edges.
    /// - Opaque tiles (`.app` icons or solid-background photos): insets inside rounded `.app` borders to remove exterior
    ///   shadows and rims, runs macOS 14+ Vision foreground subject extraction (cached per source image for instant slider
    ///   updates), and falls back to per-row edge-background separation for ultra-flat geometric tiles.
    static func embossSilhouette(from source: IconSource, threshold: Double = 0.50) throws -> CGImage {
        let clampedStrength = min(max(threshold, 0.0), 1.0)
        let w = source.width
        let h = source.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            ctx.draw(source.image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { throw IconError.renderingFailed }

        // Transparent logos, SVGs, and SF Symbols already have a clean silhouette:
        // automatically strip faint exterior drop shadows without requiring manual tuning.
        if !source.isOpaqueTile {
            let alphaLow = 0.14
            let alphaHigh = 0.28
            var maskOut = [UInt8](repeating: 0, count: w * h * 4)
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let a = Double(pixels[i + 3]) / 255.0
                if a <= alphaLow { continue }
                let s = min(1.0, (a - alphaLow) / (alphaHigh - alphaLow))
                maskOut[i + 3] = UInt8((s * 255.0).rounded())
            }
            return try makeAlphaMask(from: &maskOut, width: w, height: h)
        }

        // Opaque tile (.app / solid-background image): fetch or build cached continuous foreground score map.
        let key = ScoreCacheKey(
            imageID: ObjectIdentifier(source.image),
            width: w,
            height: h,
            fingerprint: pixelFingerprint(pixels)
        )
        let scoreMap: EmbossScoreMap
        if let cached = scoreCache.withLock({ entries in entries.first(where: { $0.key == key })?.map }) {
            scoreMap = cached
        } else {
            let computed = computeOpaqueScoreMap(source: source, pixels: pixels)
            scoreCache.withLock { entries in
                entries.removeAll(where: { $0.key == key })
                entries.append((key, computed))
                if entries.count > 6 { entries.removeFirst(entries.count - 6) }
            }
            scoreMap = computed
        }

        // Map user cutout strength (0...1, default 0.50) smoothly and monotonically with zero sudden jumps.
        let low = 0.08 + clampedStrength * 0.72
        let high = min(0.99, low + 0.14)
        var maskOut = [UInt8](repeating: 0, count: w * h * 4)
        let count = w * h
        for idx in 0..<count {
            let score = Double(scoreMap.scores[idx]) / 255.0
            if score <= low { continue }
            let strength = min(1.0, (score - low) / max(0.02, high - low))
            maskOut[idx * 4 + 3] = UInt8((strength * 255.0).rounded())
        }
        return try makeAlphaMask(from: &maskOut, width: w, height: h)
    }

    private static func pixelFingerprint(_ pixels: [UInt8]) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        let count = pixels.count
        guard count > 0 else { return hash }
        let strideStep = max(4, (count / 64) & ~3)
        for i in stride(from: 0, to: count - 3, by: strideStep) {
            let word = (UInt64(pixels[i]) << 24)
                | (UInt64(pixels[i + 1]) << 16)
                | (UInt64(pixels[i + 2]) << 8)
                | UInt64(pixels[i + 3])
            hash ^= word
            hash &*= 1099511628211
        }
        return hash
    }

    private static func computeOpaqueScoreMap(source: IconSource, pixels: [UInt8]) -> EmbossScoreMap {
        let w = source.width
        let h = source.height
        let b = source.artworkBounds
        let minX = max(0, Int(b.minX))
        let maxX = min(w - 1, Int(b.maxX) - 1)
        let minY = max(0, h - Int(b.maxY))
        let maxY = min(h - 1, h - 1 - Int(b.minY))
        guard maxX >= minX, maxY >= minY else {
            return EmbossScoreMap(width: w, height: h, scores: [UInt8](repeating: 0, count: w * h), usedVision: false)
        }

        if let visionScores = computeVisionScoreMap(
            source: source,
            minX: minX, maxX: maxX, minY: minY, maxY: maxY
        ) {
            return EmbossScoreMap(width: w, height: h, scores: visionScores, usedVision: true)
        }

        let fallbackScores = computeEdgeBackgroundScoreMap(
            source: source,
            pixels: pixels,
            minX: minX, maxX: maxX, minY: minY, maxY: maxY
        )
        return EmbossScoreMap(width: w, height: h, scores: fallbackScores, usedVision: false)
    }

    /// Runs macOS 14+ Vision foreground subject segmentation on the safe interior of an opaque tile.
    /// For macOS `.app` icons (rounded plate corners), crops inside the squircle rim first so Vision treats
    /// the plate fill as background and isolates the inner symbol cleanly.
    private static func computeVisionScoreMap(
        source: IconSource,
        minX: Int, maxX: Int, minY: Int, maxY: Int
    ) -> [UInt8]? {
        let w = source.width
        let h = source.height
        let bw = maxX - minX + 1
        let bh = maxY - minY + 1
        guard bw >= 16, bh >= 16 else { return nil }

        let insetFraction = source.hasRoundedPlateCorners ? 0.075 : 0.0
        let insetX = Int((Double(bw) * insetFraction).rounded())
        let insetY = Int((Double(bh) * insetFraction).rounded())
        let cropX = min(maxX, minX + insetX)
        let cropY = min(maxY, minY + insetY)
        let cropW = max(1, bw - insetX * 2)
        let cropH = max(1, bh - insetY * 2)
        guard cropW >= 12, cropH >= 12 else { return nil }

        // CGImage.cropping(to:) uses top-left pixel coordinates matching minX/minY.
        let cropRect = CGRect(x: cropX, y: cropY, width: cropW, height: cropH)
        guard let cropped = source.image.cropping(to: cropRect) else { return nil }

        // Downscale to <= 512 px for fast, accurate Vision inference on an opaque sRGB canvas.
        let maxEdge = 512.0
        let scale = min(1.0, maxEdge / Double(max(cropW, cropH)))
        let vw = max(16, Int((Double(cropW) * scale).rounded()))
        let vh = max(16, Int((Double(cropH) * scale).rounded()))
        guard let prepCtx = CGContext(
            data: nil,
            width: vw,
            height: vh,
            bitsPerComponent: 8,
            bytesPerRow: vw * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }
        prepCtx.interpolationQuality = .high
        prepCtx.draw(cropped, in: CGRect(x: 0, y: 0, width: vw, height: vh))
        guard let visionInput = prepCtx.makeImage() else { return nil }

        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: visionInput, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            return nil
        }

        let maskBuffer: CVPixelBuffer
        do {
            maskBuffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)
        } catch {
            return nil
        }

        guard CVPixelBufferGetPixelFormatType(maskBuffer) == kCVPixelFormatType_OneComponent32Float else {
            return nil
        }

        CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }
        guard let baseAddr = CVPixelBufferGetBaseAddress(maskBuffer) else { return nil }

        let mw = CVPixelBufferGetWidth(maskBuffer)
        let mh = CVPixelBufferGetHeight(maskBuffer)
        let floatsPerRow = CVPixelBufferGetBytesPerRow(maskBuffer) / MemoryLayout<Float>.stride
        guard mw > 1, mh > 1, floatsPerRow >= mw else { return nil }
        let floatPtr = baseAddr.assumingMemoryBound(to: Float.self)

        // Validate that Vision isolated a meaningful subject rather than empty space or the entire plate.
        var fgCount = 0
        let sampleTotal = mw * mh
        for my in 0..<mh {
            let row = my * floatsPerRow
            for mx in 0..<mw {
                if floatPtr[row + mx] > 0.5 { fgCount += 1 }
            }
        }
        let coverage = Double(fgCount) / Double(max(1, sampleTotal))
        guard coverage >= 0.015, coverage <= 0.88 else { return nil }

        var scores = [UInt8](repeating: 0, count: w * h)
        let cx = Double(minX) + Double(bw) / 2.0
        let cy = Double(minY) + Double(bh) / 2.0
        let halfW = max(1.0, Double(bw) * (0.5 - insetFraction))
        let halfH = max(1.0, Double(bh) * (0.5 - insetFraction))
        let uScale = Double(mw - 1) / Double(max(1, cropW - 1))
        let vScale = Double(mh - 1) / Double(max(1, cropH - 1))

        for y in cropY..<(cropY + cropH) {
            let ny = abs(Double(y) - cy) / halfH
            let nyPow = source.hasRoundedPlateCorners ? pow(ny, 4.6) : 0.0
            if source.hasRoundedPlateCorners && nyPow > 1.06 { continue }
            let fv = Double(y - cropY) * vScale
            let y0 = min(mh - 1, max(0, Int(fv)))
            let y1 = min(mh - 1, y0 + 1)
            let wy = fv - Double(y0)
            let row0 = y0 * floatsPerRow
            let row1 = y1 * floatsPerRow

            for x in cropX..<(cropX + cropW) {
                var edgeFade = 1.0
                if source.hasRoundedPlateCorners {
                    let nx = abs(Double(x) - cx) / halfW
                    let superellipse = pow(nx, 4.6) + nyPow
                    if superellipse >= 1.02 { continue }
                    if superellipse > 0.94 {
                        edgeFade = max(0.0, (1.02 - superellipse) / 0.08)
                    }
                }
                let fu = Double(x - cropX) * uScale
                let x0 = min(mw - 1, max(0, Int(fu)))
                let x1 = min(mw - 1, x0 + 1)
                let wx = fu - Double(x0)

                let v00 = Double(floatPtr[row0 + x0])
                let v10 = Double(floatPtr[row0 + x1])
                let v01 = Double(floatPtr[row1 + x0])
                let v11 = Double(floatPtr[row1 + x1])
                let top = v00 + (v10 - v00) * wx
                let bot = v01 + (v11 - v01) * wx
                let prob = min(1.0, max(0.0, top + (bot - top) * wy))
                scores[y * w + x] = UInt8((prob * edgeFade * 255.0).rounded())
            }
        }
        return scores
    }

    /// Fallback score map when Vision finds no distinct subject (e.g., flat 2-color geometric tiles):
    /// samples each row's side background to neutralize vertical plate gradients and normalizes color contrast.
    private static func computeEdgeBackgroundScoreMap(
        source: IconSource,
        pixels: [UInt8],
        minX: Int, maxX: Int, minY: Int, maxY: Int
    ) -> [UInt8] {
        let w = source.width
        let h = source.height
        let bw = Double(maxX - minX + 1)
        let bh = Double(maxY - minY + 1)
        let cx = Double(minX) + bw / 2.0
        let cy = Double(minY) + bh / 2.0
        let insetFraction = source.hasRoundedPlateCorners ? 0.075 : 0.0
        let halfW = max(1.0, bw * (0.5 - insetFraction))
        let halfH = max(1.0, bh * (0.5 - insetFraction))

        let sampleInsetX = max(2, Int(bw * (source.hasRoundedPlateCorners ? 0.12 : 0.02)))
        let sampleBand = max(2, Int(bw * 0.04))
        let sampleMinY = min(maxY, minY + max(2, Int(bh * (source.hasRoundedPlateCorners ? 0.12 : 0.02))))
        let sampleMaxY = max(minY, maxY - max(2, Int(bh * (source.hasRoundedPlateCorners ? 0.12 : 0.02))))

        var rowBG = [(r: Double, g: Double, b: Double, valid: Bool)](repeating: (0, 0, 0, false), count: h)
        var fallbackR = 0.0, fallbackG = 0.0, fallbackB = 0.0
        var fallbackCount = 0

        for y in sampleMinY...sampleMaxY {
            var sr = 0.0, sg = 0.0, sb = 0.0
            var sc = 0
            let leftStart = min(maxX, minX + sampleInsetX)
            let leftEnd = min(maxX, leftStart + sampleBand)
            let rightEnd = max(minX, maxX - sampleInsetX)
            let rightStart = max(minX, rightEnd - sampleBand)
            for x in leftStart...leftEnd {
                let i = (y * w + x) * 4
                let a = Double(pixels[i + 3]) / 255.0
                if a > 0.92 {
                    sr += min(1.0, Double(pixels[i]) / 255.0 / a)
                    sg += min(1.0, Double(pixels[i + 1]) / 255.0 / a)
                    sb += min(1.0, Double(pixels[i + 2]) / 255.0 / a)
                    sc += 1
                }
            }
            for x in rightStart...rightEnd {
                let i = (y * w + x) * 4
                let a = Double(pixels[i + 3]) / 255.0
                if a > 0.92 {
                    sr += min(1.0, Double(pixels[i]) / 255.0 / a)
                    sg += min(1.0, Double(pixels[i + 1]) / 255.0 / a)
                    sb += min(1.0, Double(pixels[i + 2]) / 255.0 / a)
                    sc += 1
                }
            }
            if sc > 0 {
                let rr = sr / Double(sc), rg = sg / Double(sc), rb = sb / Double(sc)
                rowBG[y] = (rr, rg, rb, true)
                fallbackR += rr; fallbackG += rg; fallbackB += rb; fallbackCount += 1
            }
        }

        guard fallbackCount > 0 else {
            return [UInt8](repeating: 0, count: w * h)
        }
        fallbackR /= Double(fallbackCount)
        fallbackG /= Double(fallbackCount)
        fallbackB /= Double(fallbackCount)

        var firstValidY = sampleMinY
        while firstValidY <= sampleMaxY && !rowBG[firstValidY].valid { firstValidY += 1 }
        var lastValidY = sampleMaxY
        while lastValidY >= sampleMinY && !rowBG[lastValidY].valid { lastValidY -= 1 }
        let topBG = firstValidY <= sampleMaxY ? rowBG[firstValidY] : (fallbackR, fallbackG, fallbackB, true)
        let botBG = lastValidY >= sampleMinY ? rowBG[lastValidY] : (fallbackR, fallbackG, fallbackB, true)
        for y in 0..<h where !rowBG[y].valid {
            rowBG[y] = y < firstValidY ? topBG : (y > lastValidY ? botBG : (fallbackR, fallbackG, fallbackB, true))
        }

        let step = max(1, min(maxX - minX + 1, maxY - minY + 1) / 48)
        var maxDist = 0.0
        for y in stride(from: minY, through: maxY, by: step) {
            let bg = rowBG[y]
            for x in stride(from: minX, through: maxX, by: step) {
                if source.hasRoundedPlateCorners {
                    let nx = abs(Double(x) - cx) / halfW
                    let ny = abs(Double(y) - cy) / halfH
                    if pow(nx, 4.6) + pow(ny, 4.6) > 1.0 { continue }
                }
                let i = (y * w + x) * 4
                let a = Double(pixels[i + 3]) / 255.0
                if a < 0.85 { continue }
                let dr = min(1.0, Double(pixels[i]) / 255.0 / a) - bg.r
                let dg = min(1.0, Double(pixels[i + 1]) / 255.0 / a) - bg.g
                let db = min(1.0, Double(pixels[i + 2]) / 255.0 / a) - bg.b
                maxDist = max(maxDist, sqrt(dr * dr + dg * dg + db * db))
            }
        }

        var scores = [UInt8](repeating: 0, count: w * h)
        guard maxDist > 0.14 else {
            // Pure flat-color tile with no inner emblem: keep clean shadow-free plate silhouette.
            for idx in 0..<(w * h) {
                let a = Double(pixels[idx * 4 + 3]) / 255.0
                if a > 0.55 {
                    scores[idx] = UInt8((min(1.0, (a - 0.55) / 0.25) * 255.0).rounded())
                }
            }
            return scores
        }

        let normDenom = max(0.35, min(1.15, maxDist * 0.85))
        for y in minY...maxY {
            let bg = rowBG[y]
            let ny = abs(Double(y) - cy) / halfH
            let nyPow = source.hasRoundedPlateCorners ? pow(ny, 4.6) : 0.0
            if source.hasRoundedPlateCorners && nyPow > 1.08 { continue }
            for x in minX...maxX {
                var edgeFade = 1.0
                if source.hasRoundedPlateCorners {
                    let nx = abs(Double(x) - cx) / halfW
                    let superellipse = pow(nx, 4.6) + nyPow
                    if superellipse >= 1.02 { continue }
                    if superellipse > 0.94 {
                        edgeFade = max(0.0, (1.02 - superellipse) / 0.08)
                    }
                }
                let i = (y * w + x) * 4
                let a = Double(pixels[i + 3]) / 255.0
                if a < 0.70 { continue }
                let dr = min(1.0, Double(pixels[i]) / 255.0 / a) - bg.r
                let dg = min(1.0, Double(pixels[i + 1]) / 255.0 / a) - bg.g
                let db = min(1.0, Double(pixels[i + 2]) / 255.0 / a) - bg.b
                let dist = sqrt(dr * dr + dg * dg + db * db)
                let normalized = min(1.0, dist / normDenom)
                scores[y * w + x] = UInt8((normalized * edgeFade * 255.0).rounded())
            }
        }
        return scores
    }

    private static func makeAlphaMask(from bufferData: inout [UInt8], width: Int, height: Int) throws -> CGImage {
        try bufferData.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ), let cg = ctx.makeImage() else { throw IconError.renderingFailed }
            return cg
        }
    }
}
