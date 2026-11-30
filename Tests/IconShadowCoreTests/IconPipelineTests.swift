import XCTest
import CoreGraphics
import ImageIO
import AppKit
@testable import IconShadowCore

final class IconPipelineTests: XCTestCase {
    func fixture() throws -> IconSource {
        let ctx = try IconRenderer.context(1024)
        // An asymmetrically padded, nonsquare image with a transparent hole.
        ctx.setFillColor(CGColor(red: 0.18, green: 0.48, blue: 0.94, alpha: 1))
        ctx.fill(CGRect(x: 80, y: 300, width: 600, height: 400))
        ctx.clear(CGRect(x: 330, y: 450, width: 100, height: 100))
        return try IconSource(image: XCTUnwrap(ctx.makeImage()))
    }

    func testTrimPreservesAspectRatioAndCoordinates() throws {
        let source = try fixture()
        XCTAssertEqual(source.contentBounds, CGRect(x: 80, y: 300, width: 600, height: 400))
        var settings = IconSettings(); settings.shadowOpacity = 0; settings.fitToMask = false
        let output = try IconRenderer.render(source, settings: settings)
        let bounds = try IconRenderer.alphaBounds(output)
        XCTAssertEqual(bounds.midX, 512, accuracy: 1)
        XCTAssertEqual(bounds.midY, 512, accuracy: 1)
        XCTAssertEqual(bounds.width, 824, accuracy: 2)
        XCTAssertEqual(bounds.width / bounds.height, 1.5, accuracy: 0.01)
        settings.horizontal = 30; settings.vertical = 50
        let moved = try IconRenderer.alphaBounds(IconRenderer.render(source, settings: settings))
        XCTAssertEqual(moved.midX, 542, accuracy: 1)
        XCTAssertEqual(moved.midY, 462, accuracy: 1)
    }

    func testExistingShadowDoesNotShrinkOrShiftArtwork() throws {
        let ctx = try IconRenderer.context(1024)
        // A finished icon: 824 px body with a wider, downward-offset faint shadow.
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.2))
        ctx.fill(CGRect(x: 74, y: 66, width: 876, height: 876))
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 100, y: 100, width: 824, height: 824))
        let source = try IconSource(image: XCTUnwrap(ctx.makeImage()))
        XCTAssertEqual(source.contentBounds.width, 876)
        XCTAssertEqual(source.artworkBounds, CGRect(x: 100, y: 100, width: 824, height: 824))
        let output = try IconRenderer.render(source, settings: IconSettings())
        let body = try IconRenderer.alphaBounds(output, threshold: 128)
        XCTAssertEqual(body.width, 824, accuracy: 1)
        XCTAssertEqual(body.height, 824, accuracy: 1)
        XCTAssertEqual(body.midX, 512, accuracy: 1)
        XCTAssertEqual(body.midY, 512, accuracy: 1)
    }

    func testFullyTranslucentArtworkStillFits() throws {
        let ctx = try IconRenderer.context(1024)
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.3))
        ctx.fill(CGRect(x: 200, y: 300, width: 400, height: 300))
        let source = try IconSource(image: XCTUnwrap(ctx.makeImage()))
        XCTAssertEqual(source.artworkBounds, source.contentBounds)
        var settings = IconSettings(); settings.shadowOpacity = 0; settings.fitToMask = false
        let bounds = try IconRenderer.alphaBounds(IconRenderer.render(source, settings: settings))
        XCTAssertEqual(bounds.width, 824, accuracy: 2)
    }

    func testTrimOffRetainsPadding() throws {
        var settings = IconSettings(); settings.shadowOpacity = 0; settings.fitToMask = false; settings.trimTransparentEdges = false
        let output = try IconRenderer.render(fixture(), settings: settings)
        let bounds = try IconRenderer.alphaBounds(output)
        XCTAssertEqual(bounds.width, 600 * 824 / 1024.0, accuracy: 2)
    }

    func testShadowFallsDownAndMaskClipsCorners() throws {
        let ctx = try IconRenderer.context(1024)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        let source = try IconSource(image: XCTUnwrap(ctx.makeImage()))
        var settings = IconSettings(); settings.fitToMask = false; settings.shadowBlur = 0; settings.shadowOffset = 30; settings.shadowOpacity = 0.5
        let out = try IconRenderer.render(source, settings: settings)
        let bounds = try IconRenderer.alphaBounds(out)
        XCTAssertEqual(bounds.minY, 70, accuracy: 1)
        XCTAssertEqual(bounds.maxY, 924, accuracy: 1)
        settings.fitToMask = true; settings.shadowOpacity = 0
        let masked = try IconRenderer.render(source, settings: settings)
        let bytes = try XCTUnwrap(masked.dataProvider?.data) as Data
        // Top-left corner of the artwork tile must become transparent.
        XCTAssertEqual(bytes[(100 * masked.bytesPerRow) + 110 * 4 + 3], 0)
        XCTAssertEqual(bytes[(512 * masked.bytesPerRow) + 512 * 4 + 3], 255)
    }

    func testNativeRasterFormatsAndOrientation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let image = try IconRenderer.resized(fixture().image, to: 64)
        let readable = Set(IconRenderer.supportedImageTypes.map(\.identifier))
        let writable = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        for id in ["public.jpeg", "public.tiff", "com.compuserve.gif", "com.microsoft.bmp", "public.jpeg-2000", "public.heic", "com.microsoft.ico"] {
            guard readable.contains(id), writable.contains(id) else { continue }
            let url = root.appendingPathComponent(UUID().uuidString) // Decode by content, not extension.
            let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, id as CFString, 1, nil))
            CGImageDestinationAddImage(dest, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(dest), id)
            let source = try IconRenderer.load(url)
            XCTAssertEqual(source.width, 64, id)
            XCTAssertEqual(source.height, 64, id)
            let result = try IconRenderer.render(source, settings: IconSettings())
            XCTAssertEqual(result.width, 1024, id)
        }
        let jpeg = root.appendingPathComponent("rotated.jpg")
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(jpeg as CFURL, "public.jpeg" as CFString, 1, nil))
        let wide = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 32)))
        CGImageDestinationAddImage(dest, wide, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        let rotated = try IconRenderer.load(jpeg)
        XCTAssertEqual(rotated.width, 32)
        XCTAssertEqual(rotated.height, 64)
    }

    func testApplicationAndVectorImport() async throws {
        try await MainActor.run {
            let app = URL(fileURLWithPath: "/System/Applications/Calculator.app")
            let source = try NativeIconImporter.load(app)
            XCTAssertEqual(source.width, 1024)
            XCTAssertEqual(source.height, 1024)
            XCTAssertGreaterThan(source.artworkBounds.width, 700)
            XCTAssertThrowsError(try NativeIconImporter.load(URL(fileURLWithPath: "/tmp/missing.app")))
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let svg = root.appendingPathComponent("artwork.svg")
            try "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"100\"><rect width=\"200\" height=\"100\" fill=\"#2678ff\"/></svg>".write(to: svg, atomically: true, encoding: .utf8)
            if NativeIconImporter.vectorTypes.contains(.svg) {
                let vector = try NativeIconImporter.load(svg)
                XCTAssertEqual(vector.width, 1024)
                XCTAssertEqual(vector.height, 512)
                XCTAssertEqual(vector.artworkBounds.width, 1024)
            }
            let pdf = root.appendingPathComponent("artwork.pdf")
            var page = CGRect(x: 0, y: 0, width: 200, height: 100)
            let context = try XCTUnwrap(CGContext(pdf as CFURL, mediaBox: &page, nil))
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray: 0.5, alpha: 1)); context.fill(page)
            context.endPDFPage(); context.closePDF()
            let vector = try NativeIconImporter.load(pdf)
            XCTAssertEqual(vector.width, 1024)
            XCTAssertEqual(vector.height, 512)
            // Finder drops application bundles as file URLs, using the same import route.
            XCTAssertTrue(NativeIconImporter.handles(app))
            XCTAssertTrue(NSItemProvider(contentsOf: app)!.hasItemConformingToTypeIdentifier("public.file-url"))
        }
    }

    func testFileDropURLDecoding() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("IconShadow-drop-\(UUID().uuidString).png")
        try IconExporter.exportPNG(fixture().image, to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let provider = NSItemProvider(contentsOf: file)!
        XCTAssertTrue(provider.hasItemConformingToTypeIdentifier("public.file-url"))
        let decoded = expectation(description: "Finder file URL representation")
        _ = provider.loadObject(ofClass: URL.self) { url, error in
            XCTAssertNil(error)
            XCTAssertEqual(url?.standardizedFileURL, file.standardizedFileURL)
            decoded.fulfill()
        }
        wait(for: [decoded], timeout: 5)
    }

    func testRejectsEmptyAndInvalidInput() throws {
        XCTAssertThrowsError(try IconSource(image: XCTUnwrap(IconRenderer.context(32).makeImage())))
        XCTAssertThrowsError(try IconRenderer.load(URL(fileURLWithPath: "/tmp/missing.png")))
        XCTAssertThrowsError(try IconRenderer.render(fixture(), settings: IconSettings(), size: 0))
    }

    func testInMemoryICNSAndSandboxSingleFileWriteFallback() async throws {
        let rendered = try IconRenderer.render(fixture(), settings: IconSettings())
        let data = try IconExporter.icnsData(rendered)
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "icns")
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 10)
        var slots = Set<String>()
        for index in 0..<CGImageSourceGetCount(source) {
            let rep = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let dpi = props?[kCGImagePropertyDPIWidth] as? Int ?? 0
            slots.insert("\(rep.width)@\(dpi)")
        }
        XCTAssertEqual(slots, ["16@72", "32@144", "32@72", "64@144", "128@72", "256@144", "256@72", "512@144", "512@72", "1024@144"])
        XCTAssertEqual(NSImage(data: data)?.representations.count, 10)

        // Simulate App Sandbox Powerbox single-file permission: writable target file inside a read-only directory.
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("IconShadow-ro-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let targetPNG = dir.appendingPathComponent("out.png")
        let targetICNS = dir.appendingPathComponent("out.icns")
        try Data().write(to: targetPNG)
        try Data().write(to: targetICNS)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
            try? fm.removeItem(at: dir)
        }
        try IconExporter.exportPNG(rendered, to: targetPNG)
        try IconExporter.exportICNS(rendered, to: targetICNS)
        XCTAssertEqual(try IconRenderer.load(targetPNG).width, 1024)
        XCTAssertEqual(try IconRenderer.load(targetICNS).width, 1024)

        // Modern Xcode apps with GENERATE_INFOPLIST_FILE may omit CFBundlePackageType.
        try await MainActor.run {
            let mainFM = FileManager.default
            let appDir = mainFM.temporaryDirectory.appendingPathComponent("IconShadow-app-\(UUID().uuidString).app")
            try mainFM.createDirectory(at: appDir.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            defer { try? mainFM.removeItem(at: appDir) }
            let info: [String: Any] = ["CFBundleIdentifier": "dev.cinmou.MinimalApp", "CFBundleExecutable": "MinimalApp"]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: appDir.appendingPathComponent("Contents/Info.plist"))
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: appDir.appendingPathComponent("Contents/MacOS/MinimalApp"))
            let loaded = try NativeIconImporter.load(appDir)
            XCTAssertEqual(loaded.width, 1024)
        }
    }

    func testFlatIconAndInitialShadowComparison() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/validation")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let ctx = try IconRenderer.context(1024)
        let rect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        ctx.clip(to: rect, mask: try IconRenderer.maskImage(in: rect))
        let colors = [CGColor(red: 0.35, green: 0.68, blue: 0.98, alpha: 1),
                      CGColor(red: 0.18, green: 0.29, blue: 0.82, alpha: 1)]
        let gradient = try XCTUnwrap(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 1]))
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
        ctx.fill(CGRect(x: 260, y: 300, width: 160, height: 440))
        ctx.fill(CGRect(x: 460, y: 300, width: 300, height: 160))
        let input = try XCTUnwrap(ctx.makeImage())
        let png = root.appendingPathComponent("flat-icon.png")
        try IconExporter.exportPNG(input, to: png)
        let source = try IconRenderer.load(png)
        try IconExporter.exportPNG(IconRenderer.render(source, settings: IconSettings()), to: root.appendingPathComponent("flat-icon-default.png"))
        var initial = IconSettings()
        initial.shadowOpacity = 0.35; initial.shadowBlur = 12; initial.shadowOffset = 6
        try IconExporter.exportPNG(IconRenderer.render(source, settings: initial), to: root.appendingPathComponent("flat-icon-initial.png"))
        try IconExporter.exportICNS(IconRenderer.render(source, settings: IconSettings()), to: root.appendingPathComponent("flat-icon.icns"))
    }

    func testPNGAndICNSRoundTripWithRealSamples() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("build/validation")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let input = root.appendingPathComponent("padded-artwork.png")
        try IconExporter.exportPNG(fixture().image, to: input)
        let decoded = try IconRenderer.load(input)
        XCTAssertEqual(decoded.contentBounds, try fixture().contentBounds)
        var report = "Host: \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        let samples = [input.path,
            "/System/Applications/Calculator.app/Contents/Resources/AppIcon.icns",
            "/System/Applications/Notes.app/Contents/Resources/AppIcon.icns",
            "/System/Applications/Preview.app/Contents/Resources/AppIcon.icns"]
        for (index, path) in samples.enumerated() {
            let url = URL(fileURLWithPath: path)
            guard FileManager.default.fileExists(atPath: path) else { continue }
            let source = try IconRenderer.load(url)
            let output = try IconRenderer.render(source, settings: IconSettings())
            let name = index == 0 ? "artwork" : url.pathComponents.dropLast(3).last!.replacingOccurrences(of: ".app", with: "")
            let png = root.appendingPathComponent("\(index)-\(name).png")
            let icns = root.appendingPathComponent("\(index)-\(name).icns")
            try IconExporter.exportPNG(output, to: png)
            try IconExporter.exportICNS(output, to: icns)
            let back = try IconRenderer.load(icns)
            XCTAssertEqual(back.width, 1024); XCTAssertEqual(back.height, 1024)
            let encoded = try XCTUnwrap(CGImageSourceCreateWithURL(icns as CFURL, nil))
            var dimensions = Set<Int>()
            for i in 0..<CGImageSourceGetCount(encoded) {
                let rep = try XCTUnwrap(CGImageSourceCreateImageAtIndex(encoded, i, nil))
                dimensions.insert(rep.width)
            }
            XCTAssertTrue(Set([16, 32, 64, 128, 256, 512, 1024]).isSubset(of: dimensions))
            let roundTripBounds = try IconRenderer.alphaBounds(back.image)
            XCTAssertEqual(roundTripBounds, try IconRenderer.alphaBounds(output))
            let props = try XCTUnwrap(CGImageSourceCreateWithURL(png as CFURL, nil))
            let pngRep = try XCTUnwrap(CGImageSourceCreateImageAtIndex(props, 0, nil))
            XCTAssertEqual(pngRep.width, 1024); XCTAssertEqual(pngRep.height, 1024)
            report += "\(path): input \(source.width)x\(source.height), alpha>2 \(source.contentBounds), body>128 \(try IconRenderer.alphaBounds(source.image, threshold: 128)); output \(roundTripBounds); ICNS sizes \(dimensions.sorted())\n"
        }
        try report.write(to: root.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
    }

    private func vectorEmblemFixture(star: Bool = false) throws -> IconSource {
        let ctx = try IconRenderer.context(1024)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        if star {
            // Original 4-point sparkle diamond emblem
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 512, y: 924))
            path.addQuadCurve(to: CGPoint(x: 924, y: 512), control: CGPoint(x: 580, y: 580))
            path.addQuadCurve(to: CGPoint(x: 512, y: 100), control: CGPoint(x: 580, y: 444))
            path.addQuadCurve(to: CGPoint(x: 100, y: 512), control: CGPoint(x: 444, y: 444))
            path.addQuadCurve(to: CGPoint(x: 512, y: 924), control: CGPoint(x: 444, y: 580))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
        } else {
            // Original layered rounded-square monogram emblem
            ctx.addPath(CGPath(roundedRect: CGRect(x: 180, y: 300, width: 420, height: 420), cornerWidth: 96, cornerHeight: 96, transform: nil))
            ctx.addPath(CGPath(roundedRect: CGRect(x: 424, y: 180, width: 420, height: 420), cornerWidth: 96, cornerHeight: 96, transform: nil))
            ctx.fillPath()
        }
        return try IconSource(image: XCTUnwrap(ctx.makeImage()))
    }

    func testFolderIconRenderingColorsEmbossAndApply() async throws {
        let vectorMark = try vectorEmblemFixture(star: false)
        let starMark = try vectorEmblemFixture(star: true)
        let (base, calcApp) = try await MainActor.run {
            let base = try FolderIconRenderer.prepareSystemFolderBase()
            let calc = try NativeIconImporter.load(URL(fileURLWithPath: "/System/Applications/Calculator.app"))
            return (base, calc)
        }
        XCTAssertGreaterThan(base.pocketTopY, 220)
        XCTAssertLessThan(base.pocketTopY, 320)
        XCTAssertGreaterThan(base.opticalCenterY, 520)
        XCTAssertLessThan(base.opticalCenterY, 610)

        // Render contact sheet of empty vs non-empty (paper sheet) + all presets + App Logo + Embossed.
        let presets: [(FolderColorPreset, IconSource?, FolderStyle, Bool)] = [
            (.systemDefault, vectorMark, .embossed, false),
            (.systemDefault, vectorMark, .embossed, true),
            (.blue, vectorMark, .embossed, true),
            (.purple, starMark, .embossed, true),
            (.pink, vectorMark, .embossed, true),
            (.red, vectorMark, .embossed, true),
            (.orange, vectorMark, .embossed, false),
            (.yellow, vectorMark, .embossed, true),
            (.green, vectorMark, .embossed, true),
            (.graphite, vectorMark, .embossed, true),
            (.systemDefault, calcApp, .appLogo, false),
            (.systemDefault, calcApp, .appLogo, true),
            (.blue, calcApp, .appLogo, true),
            (.skyBlue, calcApp, .embossed, true),
            (.custom, starMark, .embossed, true),
        ]

        let cols = 5, rows = 3, tile = 256
        guard let sheetCtx = CGContext(
            data: nil, width: cols * tile, height: rows * tile, bitsPerComponent: 8,
            bytesPerRow: cols * tile * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { XCTFail("Could not create sheet context"); return }
        sheetCtx.setFillColor(CGColor(gray: 0.94, alpha: 1))
        sheetCtx.fill(CGRect(x: 0, y: 0, width: cols * tile, height: rows * tile))

        var firstRendered: CGImage?
        var emptySample: CGImage?
        var fullSample: CGImage?
        for (idx, item) in presets.enumerated() {
            var s = FolderSettings.defaults(for: item.2)
            s.colorPreset = item.0
            s.hasFiles = item.3
            let img = try FolderIconRenderer.render(source: item.1, base: base, settings: s, size: 1024)
            XCTAssertEqual(img.width, 1024)
            XCTAssertEqual(img.height, 1024)
            if firstRendered == nil { firstRendered = img }
            if idx == 0 { emptySample = img }
            if idx == 1 { fullSample = img }
            let col = idx % cols
            let row = rows - 1 - (idx / cols)
            sheetCtx.draw(img, in: CGRect(x: col * tile, y: row * tile, width: tile, height: tile))
        }

        // Verify the white paper sheet actually renders bright white in the pocket peek slot (x=512, y=248).
        let emptyBytes = try XCTUnwrap(emptySample?.dataProvider?.data) as Data
        let fullBytes = try XCTUnwrap(fullSample?.dataProvider?.data) as Data
        let probeY = max(180, Int(base.pocketTopY) - 20)
        let offset = probeY * 1024 * 4 + 512 * 4
        XCTAssertGreaterThan(fullBytes[offset], emptyBytes[offset] + 80)
        XCTAssertGreaterThan(fullBytes[offset], 235)
        XCTAssertGreaterThan(fullBytes[offset + 1], 235)
        XCTAssertGreaterThan(fullBytes[offset + 2], 235)

        // Verify opacity profile distinguishes transparent emblems from opaque .app plates and shadowed exports.
        XCTAssertFalse(starMark.isOpaqueTile)
        XCTAssertFalse(starMark.hasExteriorShadow)
        XCTAssertTrue(calcApp.isOpaqueTile)
        XCTAssertTrue(calcApp.hasRoundedPlateCorners)
        XCTAssertTrue(calcApp.hasExteriorShadow)
        XCTAssertEqual(FolderSettings.defaults(for: .appLogo).scale, 47)
        XCTAssertEqual(FolderSettings.defaults(for: .embossed).scale, 38)
        XCTAssertTrue(FolderSettings().hasFiles)
        XCTAssertTrue(FolderSettings.defaults(for: .appLogo).hasFiles)
        XCTAssertTrue(FolderSettings.defaults(for: .embossed).hasFiles)

        // Verify an icon produced by Icon Shadow's own default App Icon settings is detected as shadowed
        // and adapts cleanly onto a folder at Apple's native ~480 px (47%) scale & ~561.5 optical center.
        let flatTileCtx = try IconRenderer.context(1024)
        flatTileCtx.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1))
        flatTileCtx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        let flatTileSource = try IconSource(image: XCTUnwrap(flatTileCtx.makeImage()))
        XCTAssertFalse(flatTileSource.hasExteriorShadow)
        let appIconRendered = try IconRenderer.render(flatTileSource, settings: IconSettings())
        let appIconSource = try IconSource(image: appIconRendered)
        XCTAssertTrue(appIconSource.hasExteriorShadow)
        var appFolderSettings = FolderSettings.defaults(for: .appLogo)
        appFolderSettings.hasFiles = true
        let appFolderOut = try FolderIconRenderer.render(source: appIconSource, base: base, settings: appFolderSettings, size: 1024)
        let appFolderBytes = try XCTUnwrap(appFolderOut.dataProvider?.data) as Data
        // Measure bright white tile placed onto the blue folder pocket.
        var tileMinX = 1024, tileMaxX = 0, tileMinY = 1024, tileMaxY = 0
        for y in 280..<860 {
            for x in 160..<864 {
                let off = (y * 1024 + x) * 4
                if appFolderBytes[off] > 235 && appFolderBytes[off + 1] > 235 && appFolderBytes[off + 2] > 235 {
                    tileMinX = min(tileMinX, x); tileMaxX = max(tileMaxX, x)
                    tileMinY = min(tileMinY, y); tileMaxY = max(tileMaxY, y)
                }
            }
        }
        let placedW = tileMaxX - tileMinX + 1
        let placedH = tileMaxY - tileMinY + 1
        let placedCY = Double(tileMinY + tileMaxY) / 2.0
        XCTAssertEqual(Double(placedW), 481, accuracy: 4)
        XCTAssertEqual(Double(placedH), 481, accuracy: 4)
        XCTAssertEqual(placedCY, base.appLogoCenterY, accuracy: 3)

        // Verify opaque .app emboss cleanly strips exterior shadow & rounded plate border, leaving only inner glyph,
        // and behaves smoothly/monotonically across cutout strength without abrupt jump at 0%.
        let calcMaskLow = try FolderIconRenderer.embossSilhouette(from: calcApp, threshold: 0.0)
        let calcMaskMid = try FolderIconRenderer.embossSilhouette(from: calcApp, threshold: 0.50)
        let calcMaskHigh = try FolderIconRenderer.embossSilhouette(from: calcApp, threshold: 0.90)
        let calcMaskBounds = try IconRenderer.alphaBounds(calcMaskMid, threshold: 48)
        XCTAssertLessThan(calcMaskBounds.width, calcApp.artworkBounds.width * 0.85)
        XCTAssertGreaterThan(calcMaskBounds.width, calcApp.artworkBounds.width * 0.25)

        func opaquePixels(_ img: CGImage) throws -> Int {
            let data = try XCTUnwrap(img.dataProvider?.data) as Data
            var count = 0
            for i in stride(from: 3, to: data.count, by: 4) where data[i] > 128 { count += 1 }
            return count
        }
        let lowCount = try opaquePixels(calcMaskLow)
        let midCount = try opaquePixels(calcMaskMid)
        let highCount = try opaquePixels(calcMaskHigh)
        XCTAssertGreaterThanOrEqual(lowCount, midCount)
        XCTAssertGreaterThanOrEqual(midCount, highCount)
        XCTAssertGreaterThan(midCount, 0)

        // Verify native Finder tag colors render with genuine high-chroma macOS hues (e.g., emerald Green has near-zero red).
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 {
            var greenSettings = FolderSettings.defaults(for: .appLogo)
            greenSettings.colorPreset = .green
            let greenImg = try FolderIconRenderer.folderBaseImage(metrics: base, settings: greenSettings)
            let greenBytes = try XCTUnwrap(greenImg.dataProvider?.data) as Data
            let midOff = (580 * 1024 + 512) * 4
            XCTAssertLessThan(greenBytes[midOff], 16)
            XCTAssertGreaterThan(greenBytes[midOff + 1], 200)
        }

        // Verify Codable persistence round-trip for IconSettings and FolderSettings.
        var customAppSettings = IconSettings()
        customAppSettings.scale = 74
        customAppSettings.shadowOpacity = 0.42
        let decodedAppSettings = try JSONDecoder().decode(IconSettings.self, from: JSONEncoder().encode(customAppSettings))
        XCTAssertEqual(decodedAppSettings, customAppSettings)

        var customFolderSettings = FolderSettings()
        customFolderSettings.style = .embossed
        customFolderSettings.colorPreset = .purple
        customFolderSettings.hasFiles = false
        customFolderSettings.embossThreshold = 0.65
        let decodedFolderSettings = try JSONDecoder().decode(FolderSettings.self, from: JSONEncoder().encode(customFolderSettings))
        XCTAssertEqual(decodedFolderSettings, customFolderSettings)

        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/validation")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if let sheet = sheetCtx.makeImage() {
            try IconExporter.exportPNG(sheet, to: root.appendingPathComponent("folder-contact-sheet.png"))
        }

        // Verify applying the rendered folder icon to a disposable temp folder persists its custom icon resource.
        let renderedFolder = try XCTUnwrap(firstRendered)
        try await MainActor.run {
            let fm = FileManager.default
            let targetDir = fm.temporaryDirectory.appendingPathComponent("IconShadow-folder-\(UUID().uuidString)")
            try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: targetDir) }
            try IconExporter.applyToFolder(renderedFolder, folderURL: targetDir)
            let fork = targetDir.appendingPathComponent("Icon\r/..namedfork/rsrc")
            let data = try Data(contentsOf: fork)
            XCTAssertFalse(data.isEmpty)
        }
    }
}
