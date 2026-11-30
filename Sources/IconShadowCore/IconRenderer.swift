import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import QuartzCore
import CoreImage

public enum IconError: LocalizedError {
    case invalidImage, emptyImage, oversizedImage, renderingFailed, exportFailed(String), applyFailed
    public var errorDescription: String? {
        switch self {
        case .invalidImage: String(localized: "Choose a supported image or macOS application.")
        case .emptyImage: String(localized: "This image is fully transparent.")
        case .oversizedImage: String(localized: "Use an image no larger than 8192 × 8192 pixels.")
        case .renderingFailed: String(localized: "Could not create the icon canvas.")
        case .exportFailed(let message): String(format: String(localized: "Export failed: %@"), message)
        case .applyFailed: String(localized: "Could not apply the icon to this folder. Check folder permissions.")
        }
    }
}

public struct IconSettings: Equatable, Codable, Sendable {
    /// Percentage of the 1024 canvas occupied by the longest artwork edge.
    public var scale: Double = 80.46875 // 824 / 1024
    public var horizontal: Double = 0
    /// Positive values move artwork down in screen coordinates.
    public var vertical: Double = 0
    public var shadowOpacity: Double = 0.25
    public var shadowBlur: Double = 15
    public var shadowOffset: Double = 8
    public var fitToMask = true
    public var trimTransparentEdges = true
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = IconSettings()
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? d.scale
        horizontal = try c.decodeIfPresent(Double.self, forKey: .horizontal) ?? d.horizontal
        vertical = try c.decodeIfPresent(Double.self, forKey: .vertical) ?? d.vertical
        shadowOpacity = try c.decodeIfPresent(Double.self, forKey: .shadowOpacity) ?? d.shadowOpacity
        shadowBlur = try c.decodeIfPresent(Double.self, forKey: .shadowBlur) ?? d.shadowBlur
        shadowOffset = try c.decodeIfPresent(Double.self, forKey: .shadowOffset) ?? d.shadowOffset
        fitToMask = try c.decodeIfPresent(Bool.self, forKey: .fitToMask) ?? d.fitToMask
        trimTransparentEdges = try c.decodeIfPresent(Bool.self, forKey: .trimTransparentEdges) ?? d.trimTransparentEdges
    }
}

public struct IconSource: Sendable {
    public let image: CGImage
    /// Core Graphics coordinates, with origin at the bottom left.
    public let contentBounds: CGRect
    /// Main artwork at alpha > 50%; excludes faint exterior shadows when fitting.
    /// Fully translucent artwork falls back to the visible-alpha bounds.
    public let artworkBounds: CGRect
    /// True when the artwork fills most of its bounds opaquely (e.g. `.app` plates or flat photos),
    /// rather than being a transparent silhouette, SVG logo, or SF Symbol.
    public let isOpaqueTile: Bool
    /// True when an opaque tile has transparent rounded corners inside `artworkBounds` (characteristic of macOS `.app` icons).
    public let hasRoundedPlateCorners: Bool
    /// True when the image already carries a baked-in exterior drop shadow around `artworkBounds`
    /// (e.g., native `.app` icons or icons exported by Icon Shadow's App Icon mode).
    public let hasExteriorShadow: Bool
    public var width: Int { image.width }
    public var height: Int { image.height }
    public init(image: CGImage) throws {
        guard image.width <= 8192, image.height <= 8192 else { throw IconError.oversizedImage }
        self.image = image
        self.contentBounds = try IconRenderer.alphaBounds(image)
        let resolvedArtworkBounds: CGRect
        do {
            resolvedArtworkBounds = try IconRenderer.alphaBounds(image, threshold: 128)
        } catch IconError.emptyImage {
            resolvedArtworkBounds = self.contentBounds
        }
        self.artworkBounds = resolvedArtworkBounds
        let profile = IconRenderer.analyzeOpacityProfile(image, contentBounds: self.contentBounds, artworkBounds: resolvedArtworkBounds)
        self.isOpaqueTile = profile.isOpaqueTile
        self.hasRoundedPlateCorners = profile.hasRoundedPlateCorners
        self.hasExteriorShadow = profile.hasExteriorShadow
    }
}

public enum IconRenderer {
    public static let canvasSize = 1024
    public static var supportedImageTypes: [UTType] {
        (CGImageSourceCopyTypeIdentifiers() as? [String] ?? []).compactMap { UTType($0) }
    }

    public static func load(_ url: URL) throws -> IconSource {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,
            [kCGImageSourceShouldCache: false] as CFDictionary),
            let type = CGImageSourceGetType(source) as String? else { throw IconError.invalidImage }
        // ICNS contains multiple representations. Explicitly select the largest.
        let count = CGImageSourceGetCount(source)
        var bestIndex = 0, bestArea = 0
        // Only icon containers and multipage TIFF use largest-representation selection.
        // Animated GIF/WebP/APNG/HEIF inputs use their first frame.
        let candidates = ["com.apple.icns", "com.microsoft.ico", "public.tiff"].contains(type) ? count : min(count, 1)
        guard candidates > 0 else { throw IconError.invalidImage }
        for index in 0..<candidates {
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let w = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
            let h = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
            guard w <= 8192, h <= 8192 else { throw IconError.oversizedImage }
            if w * h > bestArea { bestIndex = index; bestArea = w * h }
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 8192]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, bestIndex, options as CFDictionary)
        else { throw IconError.invalidImage }
        return try IconSource(image: image)
    }

    static func context(_ size: Int) throws -> CGContext {
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
            bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        else { throw IconError.renderingFailed }
        context.interpolationQuality = .high
        return context
    }

    public static func alphaBounds(_ image: CGImage, threshold: UInt8 = 2) throws -> CGRect {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let bounds: CGRect? = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let bytes = buffer.bindMemory(to: UInt8.self)
            var minX = w, minY = h, maxX = -1, maxY = -1
            for y in 0..<h { for x in 0..<w where bytes[(y * w + x) * 4 + 3] > threshold {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }}
            guard maxX >= minX else { return .null }
            // Bitmap rows run top to bottom; the renderer uses bottom-left coordinates.
            return CGRect(x: minX, y: h - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1)
        }
        guard let bounds else { throw IconError.renderingFailed }
        guard !bounds.isNull else { throw IconError.emptyImage }
        return bounds
    }

    static func analyzeOpacityProfile(
        _ image: CGImage,
        contentBounds: CGRect,
        artworkBounds: CGRect
    ) -> (isOpaqueTile: Bool, hasRoundedPlateCorners: Bool, hasExteriorShadow: Bool) {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return (false, false, false) }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return (false, false, false) }

        let minX = max(0, Int(artworkBounds.minX))
        let maxX = min(w - 1, Int(artworkBounds.maxX) - 1)
        let minY = max(0, h - Int(artworkBounds.maxY))
        let maxY = min(h - 1, h - 1 - Int(artworkBounds.minY))
        guard maxX >= minX, maxY >= minY else { return (false, false, false) }

        let step = max(1, min(maxX - minX + 1, maxY - minY + 1) / 48)
        var total = 0
        var opaque = 0
        for y in stride(from: minY, through: maxY, by: step) {
            for x in stride(from: minX, through: maxX, by: step) {
                total += 1
                if pixels[(y * w + x) * 4 + 3] > 220 { opaque += 1 }
            }
        }
        let opaqueRatio = total > 0 ? Double(opaque) / Double(total) : 0
        let isOpaque = opaqueRatio >= 0.82

        // Check whether all 4 extreme corners of artworkBounds are transparent (typical of squircle .app plates).
        let cornerInsetX = max(0, min(2, (maxX - minX) / 20))
        let cornerInsetY = max(0, min(2, (maxY - minY) / 20))
        let corners = [
            (minX + cornerInsetX, minY + cornerInsetY),
            (maxX - cornerInsetX, minY + cornerInsetY),
            (minX + cornerInsetX, maxY - cornerInsetY),
            (maxX - cornerInsetX, maxY - cornerInsetY),
        ]
        let transparentCorners = corners.filter { pixels[($0.1 * w + $0.0) * 4 + 3] < 64 }.count

        // Detect an existing downward exterior drop shadow: contentBounds extends below artworkBounds
        // by at least ~0.8% of the artwork height with dark translucent pixels directly under the bottom edge.
        let bottomSpread = artworkBounds.minY - contentBounds.minY
        let minSpread = max(4.0, artworkBounds.height * 0.008)
        var hasShadow = false
        if bottomSpread >= minSpread, maxY + 2 < h {
            let probeYStart = min(h - 1, maxY + max(2, Int(bottomSpread * 0.25)))
            let probeYEnd = min(h - 1, maxY + max(3, Int(bottomSpread * 0.65)))
            let probeXStart = minX + (maxX - minX) / 4
            let probeXEnd = maxX - (maxX - minX) / 4
            var darkTranslucent = 0
            var probeSamples = 0
            if probeXStart <= probeXEnd, probeYStart <= probeYEnd {
                let xStep = max(1, (probeXEnd - probeXStart) / 16)
                let yStep = max(1, (probeYEnd - probeYStart) / 4)
                for y in stride(from: probeYStart, through: probeYEnd, by: yStep) {
                    for x in stride(from: probeXStart, through: probeXEnd, by: xStep) {
                        let i = (y * w + x) * 4
                        let aByte = pixels[i + 3]
                        if aByte >= 4 && aByte <= 140 {
                            let a = Double(aByte) / 255.0
                            let r = min(1.0, Double(pixels[i]) / 255.0 / a)
                            let g = min(1.0, Double(pixels[i + 1]) / 255.0 / a)
                            let b = min(1.0, Double(pixels[i + 2]) / 255.0 / a)
                            let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                            if lum < 0.28 { darkTranslucent += 1 }
                        }
                        probeSamples += 1
                    }
                }
            }
            if probeSamples > 0, Double(darkTranslucent) / Double(probeSamples) >= 0.45 {
                hasShadow = true
            }
        }

        return (isOpaque, isOpaque && transparentCorners >= 3, hasShadow)
    }

    /// Native continuous corners; the radius is a measured approximation of the system mask.
    public static func maskImage(in rect: CGRect, size: Int = 1024, cornerRadiusFraction: Double = 54.0 / 208) throws -> CGImage {
        let ctx = try context(size)
        let ratio = Double(size) / 1024
        ctx.scaleBy(x: ratio, y: ratio)
        ctx.translateBy(x: rect.minX, y: rect.minY)
        let layer = CALayer()
        layer.bounds = CGRect(origin: .zero, size: rect.size)
        layer.backgroundColor = CGColor(gray: 1, alpha: 1)
        layer.cornerRadius = rect.width * cornerRadiusFraction
        layer.cornerCurve = .continuous
        layer.render(in: ctx)
        guard let image = ctx.makeImage() else { throw IconError.renderingFailed }
        return image
    }

    // CIContext is thread-safe and reused across preview/export jobs.
    static let ciContext = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])

    public static func render(_ source: IconSource, settings: IconSettings, size: Int = 1024) throws -> CGImage {
        guard size > 0, size <= 4096 else { throw IconError.renderingFailed }
        let ctx = try context(size)
        let ratio = Double(size) / 1024
        ctx.scaleBy(x: ratio, y: ratio)
        let bounds = settings.trimTransparentEdges ? source.artworkBounds :
            CGRect(x: 0, y: 0, width: source.width, height: source.height)
        let edge = 1024 * settings.scale / 100
        let factor = edge / max(bounds.width, bounds.height)
        let content = CGRect(x: 512 + settings.horizontal - bounds.width * factor / 2,
                             y: 512 - settings.vertical - bounds.height * factor / 2,
                             width: bounds.width * factor, height: bounds.height * factor)
        let artwork = CGRect(x: content.minX - bounds.minX * factor,
                             y: content.minY - bounds.minY * factor,
                             width: Double(source.width) * factor, height: Double(source.height) * factor)
        // Clip only the artwork, then cast a shadow from its final alpha (including holes).
        let layerContext = try context(size)
        layerContext.scaleBy(x: ratio, y: ratio)
        if settings.fitToMask {
            let tile = CGRect(x: 512 + settings.horizontal - edge / 2,
                              y: 512 - settings.vertical - edge / 2, width: edge, height: edge)
            let nativeMask = try maskImage(in: tile, size: size)
            layerContext.clip(to: CGRect(x: 0, y: 0, width: 1024, height: 1024), mask: nativeMask)
        }
        layerContext.draw(source.image, in: artwork)
        guard let layer = layerContext.makeImage() else { throw IconError.renderingFailed }
        if settings.shadowOpacity > 0 {
            let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
            var shadow = CIImage(cgImage: layer).applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": zero, "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: settings.shadowOpacity)])
            if settings.shadowBlur > 0 {
                shadow = shadow.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: settings.shadowBlur * ratio])
            }
            shadow = shadow.transformed(by: CGAffineTransform(translationX: 0, y: -settings.shadowOffset * ratio))
            guard let shadowImage = ciContext.createCGImage(shadow, from: CGRect(x: 0, y: 0, width: size, height: size))
            else { throw IconError.renderingFailed }
            ctx.draw(shadowImage, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        }
        ctx.draw(layer, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        guard let result = ctx.makeImage() else { throw IconError.renderingFailed }
        return result
    }

    public static func pngData(_ image: CGImage, dpi: Int? = nil) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw IconError.exportFailed(String(localized: "Could not encode PNG.")) }
        let properties = dpi.map { [kCGImagePropertyDPIWidth: $0, kCGImagePropertyDPIHeight: $0] as CFDictionary }
        CGImageDestinationAddImage(dest, image, properties)
        guard CGImageDestinationFinalize(dest) else { throw IconError.exportFailed(String(localized: "PNG encoding failed.")) }
        return data as Data
    }

    public static func resized(_ image: CGImage, to size: Int) throws -> CGImage {
        let ctx = try context(size)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        guard let result = ctx.makeImage() else { throw IconError.renderingFailed }
        return result
    }
}
