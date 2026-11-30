import SwiftUI
import AppKit
import UniformTypeIdentifiers
#if SWIFT_PACKAGE
import IconShadowCore
#endif

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var reopenMainWindow: (() -> Void)?
    var openFileURL: ((URL) -> Void)?
    private var pendingURL: URL?

    func bind(reopen: @escaping () -> Void, openFile: @escaping (URL) -> Void) {
        reopenMainWindow = reopen
        openFileURL = openFile
        if let url = pendingURL {
            pendingURL = nil
            reopen()
            openFile(url)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { reopenMainWindow?() }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: \.isFileURL) else { return }
        if let openFileURL {
            reopenMainWindow?()
            openFileURL(url)
        } else {
            pendingURL = url
        }
    }
}

@main
struct IconShadowApp: App {
    private static let privacyPolicyURL = URL(string: "https://quaint-windscreen-5b3.notion.site/Privacy-Policy-for-Icon-Shadow-428474154efe80f7a7b5cac3da7ef3bc")!
    private static let technicalSupportURL = URL(string: "https://quaint-windscreen-5b3.notion.site/Technical-Support-for-Icon-Shadow-428474154efe80efbc69f846f0c8ce73")!

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var model = EditorModel()
    var body: some Scene {
        Window("Icon Shadow", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 820, minHeight: 580)
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    openWindow(id: "main")
                    model.load(url)
                }
                .task {
                    let openMain = openWindow
                    let editor = model
                    appDelegate.bind(
                        reopen: { openMain(id: "main") },
                        openFile: { editor.load($0) }
                    )
                }
        }
        .defaultSize(width: 1020, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Icon Shadow") {
                    Self.showAboutPanel()
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("Open…", systemImage: "folder") {
                    if NSApp.keyWindow == nil {
                        openWindow(id: "main")
                        Task { @MainActor in model.open() }
                    } else {
                        model.open()
                    }
                }.keyboardShortcut("o")
                Button("Remove Image", systemImage: "xmark.circle") {
                    model.clearImage()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!model.canClearImage)
                if model.mode == .folder {
                    Button("Apply to Folder…", systemImage: "folder.badge.plus") {
                        model.applyToFolder()
                    }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                    .disabled(model.output == nil || model.busy || model.loading)
                }
                Button("Export ICNS…") { model.export(icns: true) }
                    .keyboardShortcut("e").disabled(model.output == nil || model.busy || model.loading)
                Button("Export PNG…") { model.export(icns: false) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.output == nil || model.busy || model.loading)
            }
            CommandGroup(replacing: .help) {
                Button("Technical Support") {
                    NSWorkspace.shared.open(Self.technicalSupportURL)
                }
                Button("Privacy Policy") {
                    NSWorkspace.shared.open(Self.privacyPolicyURL)
                }
            }
        }
    }

    @MainActor
    private static func showAboutPanel() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        let credits = NSMutableAttributedString()
        credits.append(NSAttributedString(
            string: String(localized: "Privacy Policy"),
            attributes: baseAttributes.merging([.link: privacyPolicyURL]) { _, new in new }
        ))
        credits.append(NSAttributedString(string: "  ·  ", attributes: baseAttributes))
        credits.append(NSAttributedString(
            string: String(localized: "Technical Support"),
            attributes: baseAttributes.merging([.link: technicalSupportURL]) { _, new in new }
        ))

        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
        ])
    }
}

enum EditorMode: String, CaseIterable, Codable, Sendable {
    case appIcon
    case folder
}

enum CanvasAppearance: String, CaseIterable, Codable, Sendable {
    case auto
    case light
    case dark

    var next: CanvasAppearance {
        switch self {
        case .auto: .light
        case .light: .dark
        case .dark: .auto
        }
    }

    var symbolName: String {
        switch self {
        case .auto: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var helpText: LocalizedStringKey {
        switch self {
        case .auto: "Background: Auto"
        case .light: "Background: Light"
        case .dark: "Background: Dark"
        }
    }
}

enum IconPreset: String, Codable, Sendable {
    case macOS26, macOS27, custom
    static let defaultForCurrentOS: IconPreset = ProcessInfo.processInfo.operatingSystemVersion.majorVersion <= 26 ? .macOS26 : .macOS27
}

private struct SavedPreferences: Codable {
    var mode: EditorMode = .appIcon
    var canvasAppearance: CanvasAppearance = .auto
    var preset: IconPreset = IconPreset.defaultForCurrentOS
    var settings: IconSettings = IconSettings()
    var folderSettings: FolderSettings = FolderSettings()
    var selectedSymbolName: String?
    var folderUsesSymbol: Bool = false
    var folderUsesEmpty: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SavedPreferences()
        mode = try c.decodeIfPresent(EditorMode.self, forKey: .mode) ?? d.mode
        canvasAppearance = try c.decodeIfPresent(CanvasAppearance.self, forKey: .canvasAppearance) ?? d.canvasAppearance
        preset = try c.decodeIfPresent(IconPreset.self, forKey: .preset) ?? d.preset
        settings = try c.decodeIfPresent(IconSettings.self, forKey: .settings) ?? d.settings
        folderSettings = try c.decodeIfPresent(FolderSettings.self, forKey: .folderSettings) ?? d.folderSettings
        selectedSymbolName = try c.decodeIfPresent(String.self, forKey: .selectedSymbolName)
        folderUsesSymbol = try c.decodeIfPresent(Bool.self, forKey: .folderUsesSymbol) ?? d.folderUsesSymbol
        folderUsesEmpty = try c.decodeIfPresent(Bool.self, forKey: .folderUsesEmpty) ?? d.folderUsesEmpty
    }
}

@MainActor @Observable
final class EditorModel {
    static let defaultPreset: IconPreset = IconPreset.defaultForCurrentOS
    private static let preferencesKey = "IconShadow.savedPreferences.v1"

    var mode: EditorMode = .appIcon
    var canvasAppearance: CanvasAppearance = .auto
    var source: IconSource?
    var output: CGImage?
    var filename = ""
    var settings = IconSettings()
    var preset: IconPreset = EditorModel.defaultPreset

    var folderSettings = FolderSettings()
    var folderBase: FolderBaseMetrics?
    var selectedSymbolName: String?
    var symbolSource: IconSource?
    var folderUsesSymbol = false
    var folderUsesEmpty = false

    var busy = false
    var loading = false
    var rendering = false
    var error: String?
    var status = String(localized: "Image or App")
    private var renderTask: Task<Void, Never>?
    private var loadID = UUID()
    private var loadingURL: URL?
    private var renderRevision = 0
    private var isAdjusting = false
    private var activeFilePanel: NSSavePanel?
    private let defaults: UserDefaults
    private var isRestoring = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        restorePreferences()
    }

    private func restorePreferences() {
        isRestoring = true
        defer { isRestoring = false }
        if let data = defaults.data(forKey: Self.preferencesKey),
           let saved = try? JSONDecoder().decode(SavedPreferences.self, from: data) {
            mode = saved.mode
            canvasAppearance = saved.canvasAppearance
            preset = saved.preset
            settings = saved.settings
            folderSettings = saved.folderSettings
            if folderSettings.colorPreset == .pink || folderSettings.colorPreset == .skyBlue {
                if let rgb = folderSettings.colorPreset.targetRGB {
                    folderSettings.customColor = rgb
                    folderSettings.colorPreset = .custom
                } else {
                    folderSettings.colorPreset = .systemDefault
                }
            }
            folderUsesEmpty = saved.folderUsesEmpty
            if saved.folderUsesSymbol,
               let symbol = saved.selectedSymbolName,
               FolderIconRenderer.isValidSymbol(symbol),
               let loaded = try? FolderIconRenderer.loadSymbol(symbol) {
                selectedSymbolName = symbol
                symbolSource = loaded
                folderUsesSymbol = true
                folderUsesEmpty = false
            }
        }
        if mode == .folder {
            ensureFolderBase()
            updateFolderStatus()
            updatePreview()
        }
    }

    func savePreferences() {
        guard !isRestoring else { return }
        var saved = SavedPreferences()
        saved.mode = mode
        saved.canvasAppearance = canvasAppearance
        saved.preset = preset
        saved.settings = settings
        saved.folderSettings = folderSettings
        saved.selectedSymbolName = selectedSymbolName
        saved.folderUsesSymbol = folderUsesSymbol
        saved.folderUsesEmpty = folderUsesEmpty
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: Self.preferencesKey)
        }
    }

    func cycleCanvasAppearance() {
        canvasAppearance = canvasAppearance.next
        savePreferences()
    }

    var canClearImage: Bool {
        guard !loading, !busy else { return false }
        switch mode {
        case .appIcon: return source != nil
        case .folder: return activeFolderArtwork != nil
        }
    }

    func clearImage() {
        guard canClearImage else { return }
        loadID = UUID()
        switch mode {
        case .appIcon:
            source = nil
            filename = ""
            output = nil
            status = String(localized: "Image or App")
        case .folder:
            source = nil
            filename = ""
            selectedSymbolName = nil
            symbolSource = nil
            folderUsesSymbol = false
            folderUsesEmpty = false
            updateFolderStatus()
            updatePreview()
        }
        savePreferences()
    }

    var activeFolderArtwork: IconSource? {
        if folderUsesEmpty { return nil }
        if folderUsesSymbol { return symbolSource }
        return source
    }

    var comparisonOriginal: CGImage? {
        switch mode {
        case .appIcon: source?.image
        case .folder: folderBase?.baseImage
        }
    }

    var canCompare: Bool {
        comparisonOriginal != nil && output != nil
    }

    var hasCanvasContent: Bool {
        mode == .folder || source != nil
    }

    var folderEmblemSummary: String {
        if folderUsesEmpty { return String(localized: "None") }
        if folderUsesSymbol, let selectedSymbolName { return selectedSymbolName }
        if source != nil, !filename.isEmpty { return filename }
        return String(localized: "None")
    }

    var canRestoreFileInFolder: Bool {
        source != nil && (folderUsesSymbol || folderUsesEmpty)
    }

    func switchMode(_ newMode: EditorMode) {
        guard mode != newMode else { return }
        mode = newMode
        if newMode == .folder {
            ensureFolderBase()
            updateFolderStatus()
            updatePreview()
        } else {
            if let source {
                status = "\(filename) · \(source.width) × \(source.height)"
                updatePreview()
            } else {
                output = nil
                status = String(localized: "Image or App")
            }
        }
        savePreferences()
    }

    func ensureFolderBase() {
        guard folderBase == nil else { return }
        do {
            folderBase = try FolderIconRenderer.prepareSystemFolderBase()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func applyPreset(_ value: IconPreset) {
        preset = value
        if value != .custom { settings = IconSettings() }
        savePreferences()
    }

    func reset() {
        if preset == .custom { preset = Self.defaultPreset }
        settings = IconSettings()
        savePreferences()
    }

    func setFolderStyle(_ newStyle: FolderStyle) {
        let oldStyle = folderSettings.style
        guard oldStyle != newStyle else { return }
        if folderSettings.scale == FolderSettings.defaultScale(for: oldStyle) {
            folderSettings.scale = FolderSettings.defaultScale(for: newStyle)
        }
        folderSettings.style = newStyle
        savePreferences()
        updatePreview()
    }

    func resetFolderSettings() {
        folderSettings = FolderSettings.defaults(for: folderSettings.style)
        savePreferences()
        updatePreview()
    }

    func selectSymbol(_ name: String) {
        do {
            let loaded = try FolderIconRenderer.loadSymbol(name)
            selectedSymbolName = name
            symbolSource = loaded
            folderUsesSymbol = true
            folderUsesEmpty = false
            setFolderStyle(.embossed)
            if mode != .folder { mode = .folder }
            ensureFolderBase()
            updateFolderStatus()
            savePreferences()
            updatePreview()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func useDroppedArtworkInFolder() {
        guard source != nil else { return }
        folderUsesSymbol = false
        folderUsesEmpty = false
        updateFolderStatus()
        savePreferences()
        updatePreview()
    }

    func clearFolderEmblem() {
        folderUsesEmpty = true
        folderUsesSymbol = false
        selectedSymbolName = nil
        symbolSource = nil
        updateFolderStatus()
        savePreferences()
        updatePreview()
    }

    private func updateFolderStatus() {
        if folderUsesEmpty {
            status = String(localized: "Empty Folder")
        } else if folderUsesSymbol, let selectedSymbolName {
            status = "\(String(localized: "Folder")) · \(selectedSymbolName)"
        } else if let source {
            status = "\(String(localized: "Folder")) · \(filename) (\(source.width) × \(source.height))"
        } else {
            status = String(localized: "Empty Folder")
        }
    }

    func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = IconRenderer.supportedImageTypes + NativeIconImporter.vectorTypes + [.applicationBundle]
        panel.treatsFilePackagesAsDirectories = false
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        presentFilePanel(panel) { [weak self] response in
            if response == .OK, let url = panel.url { self?.load(url) }
        }
    }

    /// Attach file dialogs to the editor without entering a nested application-modal
    /// event loop from a SwiftUI button action. Keep only one panel active at a time.
    private func presentFilePanel(_ panel: NSSavePanel,
                                  completion: @escaping @MainActor (NSApplication.ModalResponse) -> Void) {
        if let activeFilePanel {
            activeFilePanel.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSApp.keyWindow ?? NSApp.mainWindow
        if let sheet = window?.attachedSheet {
            sheet.makeKeyAndOrderFront(nil)
            return
        }
        activeFilePanel = panel
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            self?.activeFilePanel = nil
            completion(response)
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            // A menu command may arrive before the editor has a key window.
            panel.begin(completionHandler: finish)
        }
    }

    func load(_ url: URL) {
        let standardized = url.standardizedFileURL
        if loading, loadingURL == standardized { return }
        let id = UUID(); loadID = id
        loadingURL = standardized
        loading = true
        let isApp = url.pathExtension.lowercased() == "app"
        Task {
            do {
                let loaded: IconSource
                if NativeIconImporter.handles(url) {
                    loaded = try NativeIconImporter.load(url)
                } else {
                    loaded = try await Task.detached(priority: .userInitiated) {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        return try IconRenderer.load(url)
                    }.value
                }
                guard loadID == id else { return }
                let baseName = url.deletingPathExtension().lastPathComponent
                source = loaded; filename = baseName.isEmpty ? "Icon" : baseName
                folderUsesSymbol = false
                folderUsesEmpty = false
                if isApp { setFolderStyle(.appLogo) }
                loading = false; loadingURL = nil; output = nil
                if mode == .folder {
                    ensureFolderBase()
                    updateFolderStatus()
                } else {
                    status = "\(url.lastPathComponent) · \(loaded.width) × \(loaded.height)"
                }
                savePreferences()
                updatePreview()
            } catch {
                guard loadID == id else { return }
                loading = false; loadingURL = nil; self.error = error.localizedDescription
                if hasCanvasContent, output == nil { updatePreview() }
            }
        }
    }

    func setAdjusting(_ value: Bool) {
        guard isAdjusting != value else { return }
        isAdjusting = value
        updatePreview()
    }

    func updatePreview() {
        renderRevision += 1
        if mode == .folder { ensureFolderBase() }
        guard hasCanvasContent, !loading, renderTask == nil else { return }
        if mode == .folder, folderBase == nil { return }
        rendering = true
        // One in-flight render. Changes arriving during it are coalesced into the
        // next snapshot, rather than spawning unstructured work for every event.
        renderTask = Task {
            defer { renderTask = nil; rendering = false }
            renderLoop: while hasCanvasContent, !loading {
                let revision = renderRevision
                let currentLoadID = loadID
                let currentMode = mode
                let size = isAdjusting ? 512 : 1024
                do {
                    let image: CGImage
                    switch currentMode {
                    case .appIcon:
                        guard let source else { break renderLoop }
                        let current = settings
                        image = try await Task.detached(priority: .userInitiated) {
                            try autoreleasepool {
                                try IconRenderer.render(source, settings: current, size: size)
                            }
                        }.value
                    case .folder:
                        guard let base = folderBase else { break renderLoop }
                        let artwork = activeFolderArtwork
                        let current = folderSettings
                        image = try await Task.detached(priority: .userInitiated) {
                            try autoreleasepool {
                                try FolderIconRenderer.render(source: artwork, base: base, settings: current, size: size)
                            }
                        }.value
                    }
                    // Keep intermediate frames visible during dragging, but never
                    // publish an old document after a different file is opened.
                    if currentLoadID == loadID, currentMode == mode { output = image }
                } catch {
                    if currentLoadID == loadID, revision == renderRevision {
                        self.error = error.localizedDescription
                    }
                }
                if revision == renderRevision { break }
            }
        }
    }

    private func defaultExportBaseName() -> String {
        switch mode {
        case .appIcon:
            return filename.isEmpty ? "Icon" : filename
        case .folder:
            if folderUsesEmpty { return "Folder" }
            if folderUsesSymbol, let selectedSymbolName { return selectedSymbolName }
            return filename.isEmpty ? "Folder" : filename
        }
    }

    func export(icns: Bool) {
        guard !busy, !loading else { return }
        let currentMode = mode
        if currentMode == .appIcon, source == nil { return }
        if currentMode == .folder {
            ensureFolderBase()
            guard folderBase != nil else { return }
        }
        let appSource = source
        let appSnapshot = settings
        let folderArtwork = activeFolderArtwork
        let folderSnapshot = folderSettings
        let base = folderBase

        let panel = NSSavePanel()
        panel.allowedContentTypes = icns ? [.icns] : [.png]
        panel.nameFieldStringValue = "\(defaultExportBaseName()).\(icns ? "icns" : "png")"
        panel.canCreateDirectories = true
        presentFilePanel(panel) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.writeExport(
                mode: currentMode,
                appSource: appSource,
                appSettings: appSnapshot,
                folderArtwork: folderArtwork,
                folderBase: base,
                folderSettings: folderSnapshot,
                to: url,
                icns: icns
            )
        }
    }

    private func writeExport(
        mode currentMode: EditorMode,
        appSource: IconSource?,
        appSettings: IconSettings,
        folderArtwork: IconSource?,
        folderBase: FolderBaseMetrics?,
        folderSettings: FolderSettings,
        to url: URL,
        icns: Bool
    ) {
        busy = true
        Task {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                try await Task.detached(priority: .userInitiated) {
                    let image: CGImage
                    switch currentMode {
                    case .appIcon:
                        guard let appSource else { throw IconError.renderingFailed }
                        image = try IconRenderer.render(appSource, settings: appSettings)
                    case .folder:
                        guard let folderBase else { throw IconError.renderingFailed }
                        image = try FolderIconRenderer.render(source: folderArtwork, base: folderBase, settings: folderSettings)
                    }
                    if icns { try IconExporter.exportICNS(image, to: url) }
                    else { try IconExporter.exportPNG(image, to: url) }
                }.value
                busy = false
                status = String(format: String(localized: "Exported %@"), url.lastPathComponent)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch { busy = false; self.error = error.localizedDescription }
        }
    }

    func applyToFolder() {
        guard mode == .folder, !busy, !loading else { return }
        ensureFolderBase()
        guard let base = folderBase else { return }
        let artwork = activeFolderArtwork
        let snapshot = folderSettings

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Apply Icon")
        panel.message = String(localized: "Choose a folder to apply this icon.")
        presentFilePanel(panel) { [weak self] response in
            guard response == .OK, let folderURL = panel.url else { return }
            self?.performApplyToFolder(artwork: artwork, base: base, settings: snapshot, folderURL: folderURL)
        }
    }

    private func performApplyToFolder(
        artwork: IconSource?,
        base: FolderBaseMetrics,
        settings snapshot: FolderSettings,
        folderURL: URL
    ) {
        busy = true
        Task {
            do {
                let image = try await Task.detached(priority: .userInitiated) {
                    try FolderIconRenderer.render(source: artwork, base: base, settings: snapshot)
                }.value
                try IconExporter.applyToFolder(image, folderURL: folderURL)
                busy = false
                status = String(format: String(localized: "Applied to %@"), folderURL.lastPathComponent)
                NSWorkspace.shared.activateFileViewerSelecting([folderURL])
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }
}

struct ContentView: View {
    @Bindable var model: EditorModel
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var comparison = false
    @State private var targeted = false
    @State private var showingSymbolPicker = false
    @State private var colorPanelBridge = FolderColorPanelBridge()

    private var isDarkCanvas: Bool {
        switch model.canvasAppearance {
        case .auto: systemColorScheme == .dark
        case .light: false
        case .dark: true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack {
                    (isDarkCanvas ? Color(white: 0.14) : Color(white: 0.92))
                    if model.hasCanvasContent {
                        HStack(spacing: 0) {
                            if comparison, let original = model.comparisonOriginal {
                                preview(original, label: "Original", edge: previewEdge(geo.size))
                            }
                            if let output = model.output {
                                preview(output, label: "Processed", edge: previewEdge(geo.size))
                            }
                        }.padding(20)
                    } else {
                        ContentUnavailableView {
                            Label("Drop Image or App", systemImage: "square.dashed")
                        } actions: {
                            Button("Open…") { model.open() }.keyboardShortcut("o")
                        }
                    }
                    if targeted {
                        Rectangle().stroke(.tint, lineWidth: 4)
                            .background(.tint.opacity(0.08)).allowsHitTesting(false)
                    }
                    if model.loading {
                        ProgressView("Opening…").padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .clipped()
                // The canvas has its own background independent of the window's
                // appearance. Resolve semantic text/control colors in that scheme.
                .environment(\.colorScheme, isDarkCanvas ? .dark : .light)
            }
            Divider()
            HStack(spacing: 8) {
                if model.rendering { ProgressView().controlSize(.mini) }
                Text(model.status).lineLimit(1).truncationMode(.middle)
                Spacer()
                if model.hasCanvasContent { Text("1024 × 1024").monospacedDigit() }
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 8)
        }
        .navigationTitle("Icon Shadow")
        .inspector(isPresented: .constant(true)) {
            inspector.inspectorColumnWidth(min: 272, ideal: 288, max: 320)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Open…", systemImage: "folder") { model.open() }
                    .labelStyle(.iconOnly)
                    .help("Open Image or App (⌘O)").disabled(model.loading)
            }
            ToolbarItem(placement: .navigation) {
                Button {
                    model.clearImage()
                } label: {
                    Label("Remove Image", systemImage: "xmark.circle")
                }
                .labelStyle(.iconOnly)
                .help("Remove Image (⌘⌫)")
                .disabled(!model.canClearImage)
            }
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: Binding(get: { model.mode }, set: { model.switchMode($0) })) {
                    Text("App Icon").tag(EditorMode.appIcon)
                    Text("Folder").tag(EditorMode.folder)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Toggle(isOn: $comparison) { Label("Compare", systemImage: "rectangle.split.2x1") }
                    .help("Compare the original and processed icon").disabled(!model.canCompare)
                    .toggleStyle(.button)
                    .labelStyle(.iconOnly)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.cycleCanvasAppearance()
                } label: {
                    Label("Background", systemImage: model.canvasAppearance.symbolName)
                }
                .labelStyle(.iconOnly)
                .help(model.canvasAppearance.helpText)
                .accessibilityLabel(Text(model.canvasAppearance.helpText))
            }
        }
        .onDisappear {
            colorPanelBridge.unbind()
        }
        .onChange(of: model.canCompare) {
            if !model.canCompare { comparison = false }
        }
        .onChange(of: model.settings) {
            if model.settings != IconSettings() { model.preset = .custom }
            model.savePreferences()
            if model.mode == .appIcon { model.updatePreview() }
        }
        .onChange(of: model.folderSettings) {
            model.savePreferences()
            if model.mode == .folder { model.updatePreview() }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: \.isFileURL) else { return false }
            model.load(url)
            return true
        } isTargeted: { targeted = $0 }
        .alert("Unable to Complete the Operation", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .overlay(alignment: .bottom) {
            if model.busy { ProgressView("Exporting…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10)).padding() }
        }
    }

    private func previewEdge(_ size: CGSize) -> CGFloat {
        max(1, min(size.width / (comparison ? 2 : 1) - 40, size.height - 80))
    }

    private func preview(_ image: CGImage, label: LocalizedStringKey, edge: CGFloat) -> some View {
        VStack(spacing: 8) {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(width: edge, height: edge)
            if comparison {
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var inspector: some View {
        Form {
            if model.mode == .appIcon {
                appIconInspectorSections
            } else {
                folderInspectorSections
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                if model.mode == .folder {
                    VStack(spacing: 8) {
                        Button { model.applyToFolder() } label: {
                            Label("Apply to Folder…", systemImage: "folder.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        HStack(spacing: 8) {
                            Button { model.export(icns: false) } label: {
                                Text("PNG…").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .help("Export PNG… (⇧⌘E)")
                            Button { model.export(icns: true) } label: {
                                Text("ICNS…").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .help("Export ICNS… (⌘E)")
                        }
                        .controlSize(.regular)
                    }
                    .disabled(model.output == nil || model.busy || model.loading)
                    .padding(14)
                } else {
                    HStack(spacing: 8) {
                        Button { model.export(icns: false) } label: {
                            Text("PNG…").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .help("Export PNG… (⇧⌘E)")
                        Button { model.export(icns: true) } label: {
                            Text("ICNS…").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .help("Export ICNS… (⌘E)")
                    }
                    .controlSize(.large)
                    .disabled(model.output == nil || model.busy || model.loading)
                    .padding(14)
                }
            }
            .background(.bar)
        }
    }

    @ViewBuilder
    private var appIconInspectorSections: some View {
        Section {
            Picker("Preset", selection: Binding(get: { model.preset }, set: { model.applyPreset($0) })) {
                Text("macOS 26").tag(IconPreset.macOS26)
                Text("macOS 27").tag(IconPreset.macOS27)
                if model.preset == .custom { Text("Custom").tag(IconPreset.custom) }
            }
            .labelsHidden()
            .help("Both versions use the same measured static outline and shadow. Glass materials are already baked into your artwork.")
        } header: {
            HStack {
                Text("Preset")
                Spacer()
                Button("Reset") { model.reset() }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .disabled(model.settings == IconSettings())
            }
        }
        Section("Artwork") {
            parameter("Scale", value: $model.settings.scale, range: 30...100, defaultValue: IconSettings().scale, unit: "%")
            parameter("X", value: $model.settings.horizontal, range: -180...180, defaultValue: 0)
            parameter("Y", value: $model.settings.vertical, range: -180...180, defaultValue: 0)
            Toggle("Round Mask", isOn: $model.settings.fitToMask)
                .help("Fit to the native continuous-corner mask while preserving the artwork’s proportions.")
            Toggle("Trim Edges", isOn: $model.settings.trimTransparentEdges)
                .help("Remove transparent padding before scaling the artwork.")
        }
        Section("Shadow") {
            parameter("Opacity", value: $model.settings.shadowOpacity, range: 0...0.7, defaultValue: IconSettings().shadowOpacity, unit: "%", multiplier: 100)
            parameter("Blur", value: $model.settings.shadowBlur, range: 0...60, defaultValue: IconSettings().shadowBlur)
            parameter("Offset", value: $model.settings.shadowOffset, range: -40...60, defaultValue: IconSettings().shadowOffset)
        }
    }

    @ViewBuilder
    private var folderInspectorSections: some View {
        Section {
            Picker("Style", selection: Binding(get: { model.folderSettings.style }, set: { model.setFolderStyle($0) })) {
                Text("Logo").tag(FolderStyle.appLogo)
                Text("Embossed").tag(FolderStyle.embossed)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(spacing: 8) {
                Text("Emblem")
                Spacer()
                Menu {
                    Button {
                        showingSymbolPicker = true
                    } label: {
                        Label("Choose Symbol…", systemImage: "sparkles")
                    }
                    Button {
                        model.open()
                    } label: {
                        Label("Choose File…", systemImage: "folder")
                    }
                    if model.canRestoreFileInFolder {
                        Button {
                            model.useDroppedArtworkInFolder()
                        } label: {
                            Label(String(format: String(localized: "Use Dropped File (%@)"), model.filename), systemImage: "photo")
                        }
                    }
                    if model.activeFolderArtwork != nil {
                        Divider()
                        Button {
                            model.clearFolderEmblem()
                        } label: {
                            Label("None", systemImage: "slash.circle")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if model.folderUsesSymbol, let sym = model.selectedSymbolName {
                            Image(systemName: sym)
                                .font(.system(size: 11, weight: .medium))
                        } else if model.activeFolderArtwork != nil {
                            Image(systemName: "app.dashed")
                                .font(.system(size: 11, weight: .medium))
                        }
                        Text(model.folderEmblemSummary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: 136, alignment: .trailing)
                }
                .menuStyle(.button)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
                .popover(isPresented: $showingSymbolPicker, arrowEdge: .leading) {
                    SymbolPickerView(selected: model.selectedSymbolName) { name in
                        model.selectSymbol(name)
                        showingSymbolPicker = false
                    }
                }
            }

            FolderColorPaletteView(
                preset: $model.folderSettings.colorPreset,
                customColor: $model.folderSettings.customColor,
                onOpenCustomColorPanel: {
                    model.folderSettings.colorPreset = .custom
                    colorPanelBridge.open(initial: model.folderSettings.customColor) { updated in
                        model.folderSettings.customColor = updated
                        model.folderSettings.colorPreset = .custom
                    }
                }
            )

            Toggle("Paper Sheet", isOn: $model.folderSettings.hasFiles)
                .help("Show a white paper sheet tucked inside the folder, matching non-empty macOS folders.")
        } header: {
            HStack {
                Text("Appearance")
                Spacer()
                Button("Reset") { model.resetFolderSettings() }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .disabled(isDefaultFolderSettings)
            }
        }

        Section("Layout") {
            parameter(
                "Scale",
                value: $model.folderSettings.scale,
                range: 15...65,
                defaultValue: FolderSettings.defaultScale(for: model.folderSettings.style),
                unit: "%"
            )
            parameter("X", value: $model.folderSettings.horizontal, range: -220...220, defaultValue: 0)
            parameter("Y", value: $model.folderSettings.vertical, range: -220...220, defaultValue: 0)
            Toggle("Trim Edges", isOn: $model.folderSettings.trimTransparentEdges)
                .help("Remove transparent padding before scaling the artwork.")
        }

        Section("Effects") {
            if model.folderSettings.style == .embossed {
                parameter("Depth", value: $model.folderSettings.embossDepth, range: 0...1.5, defaultValue: 1.0, unit: "%", multiplier: 100)
                if model.activeFolderArtwork?.isOpaqueTile == true {
                    parameter("Cutout", value: $model.folderSettings.embossThreshold, range: 0...1, defaultValue: 0.50, unit: "%", multiplier: 100)
                        .help("Adjust background removal strength for opaque images and apps.")
                }
            } else {
                if model.activeFolderArtwork?.hasExteriorShadow != true || model.folderSettings.roundLogoCorners {
                    parameter("Shadow", value: $model.folderSettings.badgeShadowOpacity, range: 0...0.6, defaultValue: 0.22, unit: "%", multiplier: 100)
                }
                Toggle("Round Corners", isOn: $model.folderSettings.roundLogoCorners)
                    .help("Clip square artwork with native continuous corners.")
            }
        }
    }

    private var isDefaultFolderSettings: Bool {
        model.folderSettings == FolderSettings.defaults(for: model.folderSettings.style)
    }

    private func parameter(
        _ title: LocalizedStringKey,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        defaultValue: Double,
        unit: String = "px",
        multiplier: Double = 1
    ) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value.wrappedValue * multiplier).rounded()))\(unit == "%" ? "%" : " px")")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                value.wrappedValue = defaultValue
            }
            .help("Double-click to reset")
            Slider(value: value, in: range, onEditingChanged: model.setAdjusting)
                .controlSize(.small).accessibilityLabel(title)
        }.padding(.vertical, 3)
    }
}

@MainActor
private final class FolderColorPanelBridge: NSObject {
    private var onSelect: ((FolderRGB) -> Void)?
    private var isSyncing = false

    func open(initial: FolderRGB, onSelect: @escaping (FolderRGB) -> Void) {
        self.onSelect = onSelect
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        isSyncing = true
        panel.color = NSColor(srgbRed: initial.red, green: initial.green, blue: initial.blue, alpha: 1)
        isSyncing = false
        panel.setTarget(self)
        panel.setAction(#selector(handleColorChange(_:)))
        panel.makeKeyAndOrderFront(nil)
    }

    func unbind() {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        onSelect = nil
    }

    @objc private func handleColorChange(_ sender: NSColorPanel) {
        guard !isSyncing, let srgb = sender.color.usingColorSpace(.sRGB) else { return }
        onSelect?(FolderRGB(
            red: Double(srgb.redComponent),
            green: Double(srgb.greenComponent),
            blue: Double(srgb.blueComponent)
        ))
    }
}

private struct FolderColorPaletteView: View {
    @Binding var preset: FolderColorPreset
    @Binding var customColor: FolderRGB
    let onOpenCustomColorPanel: () -> Void

    private let presets: [FolderColorPreset] = [
        .systemDefault, .red, .orange, .yellow,
        .green, .blue, .purple, .graphite,
    ]

    private static let rainbowGradient = AngularGradient(
        colors: [
            Color(.sRGB, red: 0.96, green: 0.36, blue: 0.36),
            Color(.sRGB, red: 0.98, green: 0.65, blue: 0.24),
            Color(.sRGB, red: 0.97, green: 0.85, blue: 0.25),
            Color(.sRGB, red: 0.35, green: 0.82, blue: 0.46),
            Color(.sRGB, red: 0.24, green: 0.78, blue: 0.92),
            Color(.sRGB, red: 0.26, green: 0.52, blue: 0.96),
            Color(.sRGB, red: 0.72, green: 0.42, blue: 0.92),
            Color(.sRGB, red: 0.96, green: 0.38, blue: 0.64),
            Color(.sRGB, red: 0.96, green: 0.36, blue: 0.36),
        ],
        center: .center
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Color")
                Spacer()
                Text(label(for: preset))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                ForEach(presets) { item in
                    swatchButton(for: item)
                    Spacer(minLength: 2)
                }
                customWheelButton
            }
        }
        .padding(.vertical, 2)
    }

    private func swatchButton(for item: FolderColorPreset) -> some View {
        let selected = preset == item
        return Button {
            preset = item
        } label: {
            swatch(for: item, selected: selected)
        }
        .buttonStyle(.plain)
        .help(label(for: item))
        .accessibilityLabel(label(for: item))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var customWheelButton: some View {
        let selected = preset == .custom
        return Button {
            onOpenCustomColorPanel()
        } label: {
            ZStack {
                if selected {
                    Circle()
                        .strokeBorder(Self.rainbowGradient, lineWidth: 2.5)
                    Circle()
                        .fill(Color(.sRGB, red: customColor.red, green: customColor.green, blue: customColor.blue))
                        .frame(width: 11, height: 11)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                        }
                } else {
                    Circle()
                        .strokeBorder(Self.rainbowGradient, lineWidth: 4.5)
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                }
            }
            .frame(width: 18, height: 18)
            .overlay {
                if selected {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.45), lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                }
            }
            .frame(width: 22, height: 22)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Custom Color…")
        .accessibilityLabel("Custom Color…")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func swatch(for item: FolderColorPreset, selected: Bool) -> some View {
        ZStack {
            if item == .systemDefault {
                // Split two-tone swatch (left native sky-blue, right neutral surface) unmistakably
                // communicates "System Default / Untinted" without colliding with solid Blue.
                ZStack {
                    Circle()
                        .fill(Color.primary.opacity(0.08))
                    HalfCircleLeft()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(.sRGB, red: 0.45, green: 0.82, blue: 0.98),
                                    Color(.sRGB, red: 0.28, green: 0.70, blue: 0.94),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
                .frame(width: 18, height: 18)
                .overlay {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.75)
                }
            } else if let rgb = item.targetRGB {
                Circle()
                    .fill(Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue))
                    .frame(width: 18, height: 18)
                    .overlay {
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
                    }
            }
            if selected {
                Circle()
                    .strokeBorder(Color.primary.opacity(0.45), lineWidth: 1.5)
                    .frame(width: 22, height: 22)
            }
        }
        .frame(width: 22, height: 22)
        .contentShape(Circle())
    }

    private func label(for item: FolderColorPreset) -> LocalizedStringKey {
        switch item {
        case .systemDefault: "Default"
        case .skyBlue: "Sky Blue"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .graphite: "Gray"
        case .custom: "Custom"
        }
    }
}

private struct HalfCircleLeft: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

private struct SymbolPickerView: View {
    let selected: String?
    let onSelect: (String) -> Void
    @State private var query = ""

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filtered: [FolderSymbolPreset] {
        guard !trimmedQuery.isEmpty else { return FolderIconRenderer.curatedSymbols }
        let q = trimmedQuery.lowercased()
        return FolderIconRenderer.curatedSymbols.filter {
            $0.name.lowercased().contains(q) || $0.keywords.lowercased().contains(q)
        }
    }

    private var exactCustomSymbol: String? {
        guard !trimmedQuery.isEmpty,
              !FolderIconRenderer.curatedSymbols.contains(where: { $0.name == trimmedQuery }),
              FolderIconRenderer.isValidSymbol(trimmedQuery)
        else { return nil }
        return trimmedQuery
    }

    var body: some View {
        VStack(spacing: 10) {
            TextField("Search or enter SF Symbol name…", text: $query)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if let exact = exactCustomSymbol {
                        onSelect(exact)
                    } else if let first = filtered.first {
                        onSelect(first.name)
                    }
                }

            if let exact = exactCustomSymbol {
                Button {
                    onSelect(exact)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: exact)
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 22)
                        Text(exact).lineLimit(1)
                        Spacer()
                        Text("Use Symbol").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(filtered) { item in
                        Button {
                            onSelect(item.name)
                        } label: {
                            Image(systemName: item.name)
                                .font(.system(size: 18, weight: .medium))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(
                                    selected == item.name ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                                .overlay {
                                    if selected == item.name {
                                        RoundedRectangle(cornerRadius: 7)
                                            .strokeBorder(Color.accentColor, lineWidth: 1.5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help(item.name)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(12)
        .frame(width: 300, height: 340)
    }
}
