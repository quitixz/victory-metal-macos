import AppKit
import Foundation
import QuartzCore

// MARK: - Settings Model

private struct LauncherSettings: Codable, Equatable, Sendable {
    var gameExePath: String = ""
    var backend: String = "metal" // "metal" | "d3d12"
    var preset: String = "balanced" // "balanced" | "turbo" | "custom"
    var renderScale: Double = 1.0
    var upscaler: Int = 6
    var fpsLimit: String = "30" // "30" | "60" | "120" | "unlimited"
    var gpuBudgetMB: Int = 8704

    var inplaceBuffers: Bool = true
    var heapWorker: Bool = true
    var asyncCompute: Bool = false
    var asyncPresent: Bool = true
    var writableAlias: Bool = true
    var uavSizeFix: Bool = true
    var skipBink: Bool = true
    var pinCores: Bool = true
    var pipelineArchive: Bool = true
    var gpuHeaps: Bool = true
    var flight1: Bool = true
    var textureBack: Bool = true
    var rosettaCpuOpt: Bool = true
    var metalfx: Bool = false
    var framegen: Bool = false
    var showHud: Bool = false

    var skipPropSLOD: Bool = false
    var skipGrassImposters: Bool = false
    var skipDistantLights: Bool = false
    var skipPedSLOD: Bool = false
    var skipWeaponSLOD: Bool = false

    var preloadBeforeLaunch: Bool = true
    var showSplashUI: Bool = true
    var recordPipelineBook: Bool = false
    var extraArgs: String = ""
    var settingsVersion: Int = 7

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = LauncherSettings()
        gameExePath = try c.decodeIfPresent(String.self, forKey: .gameExePath) ?? def.gameExePath
        backend = try c.decodeIfPresent(String.self, forKey: .backend) ?? def.backend
        preset = try c.decodeIfPresent(String.self, forKey: .preset) ?? def.preset
        renderScale = try c.decodeIfPresent(Double.self, forKey: .renderScale) ?? def.renderScale
        upscaler = try c.decodeIfPresent(Int.self, forKey: .upscaler) ?? def.upscaler
        fpsLimit = try c.decodeIfPresent(String.self, forKey: .fpsLimit) ?? def.fpsLimit
        gpuBudgetMB = try c.decodeIfPresent(Int.self, forKey: .gpuBudgetMB) ?? def.gpuBudgetMB

        inplaceBuffers = try c.decodeIfPresent(Bool.self, forKey: .inplaceBuffers) ?? def.inplaceBuffers
        heapWorker = try c.decodeIfPresent(Bool.self, forKey: .heapWorker) ?? def.heapWorker
        asyncCompute = try c.decodeIfPresent(Bool.self, forKey: .asyncCompute) ?? def.asyncCompute
        asyncPresent = try c.decodeIfPresent(Bool.self, forKey: .asyncPresent) ?? def.asyncPresent
        writableAlias = try c.decodeIfPresent(Bool.self, forKey: .writableAlias) ?? def.writableAlias
        uavSizeFix = try c.decodeIfPresent(Bool.self, forKey: .uavSizeFix) ?? def.uavSizeFix
        skipBink = try c.decodeIfPresent(Bool.self, forKey: .skipBink) ?? def.skipBink
        pinCores = try c.decodeIfPresent(Bool.self, forKey: .pinCores) ?? def.pinCores
        pipelineArchive = try c.decodeIfPresent(Bool.self, forKey: .pipelineArchive) ?? def.pipelineArchive
        gpuHeaps = try c.decodeIfPresent(Bool.self, forKey: .gpuHeaps) ?? def.gpuHeaps
        flight1 = try c.decodeIfPresent(Bool.self, forKey: .flight1) ?? def.flight1
        textureBack = try c.decodeIfPresent(Bool.self, forKey: .textureBack) ?? def.textureBack
        rosettaCpuOpt = try c.decodeIfPresent(Bool.self, forKey: .rosettaCpuOpt) ?? def.rosettaCpuOpt
        metalfx = try c.decodeIfPresent(Bool.self, forKey: .metalfx) ?? def.metalfx
        framegen = try c.decodeIfPresent(Bool.self, forKey: .framegen) ?? def.framegen
        showHud = try c.decodeIfPresent(Bool.self, forKey: .showHud) ?? def.showHud

        skipPropSLOD = try c.decodeIfPresent(Bool.self, forKey: .skipPropSLOD) ?? def.skipPropSLOD
        skipGrassImposters = try c.decodeIfPresent(Bool.self, forKey: .skipGrassImposters) ?? def.skipGrassImposters
        skipDistantLights = try c.decodeIfPresent(Bool.self, forKey: .skipDistantLights) ?? def.skipDistantLights
        skipPedSLOD = try c.decodeIfPresent(Bool.self, forKey: .skipPedSLOD) ?? def.skipPedSLOD
        skipWeaponSLOD = try c.decodeIfPresent(Bool.self, forKey: .skipWeaponSLOD) ?? def.skipWeaponSLOD

        preloadBeforeLaunch = try c.decodeIfPresent(Bool.self, forKey: .preloadBeforeLaunch) ?? def.preloadBeforeLaunch
        showSplashUI = try c.decodeIfPresent(Bool.self, forKey: .showSplashUI) ?? def.showSplashUI
        recordPipelineBook = try c.decodeIfPresent(Bool.self, forKey: .recordPipelineBook) ?? def.recordPipelineBook
        extraArgs = try c.decodeIfPresent(String.self, forKey: .extraArgs) ?? def.extraArgs
        let loadedVersion = try c.decodeIfPresent(Int.self, forKey: .settingsVersion) ?? 1
        settingsVersion = 7
        if loadedVersion < 2 {
            textureBack = true
        }
        if loadedVersion < 5 {
            upscaler = 6
            renderScale = 1.0
            metalfx = false
            framegen = false
        }
        if loadedVersion < 6 {
            if gpuBudgetMB > 8704 { gpuBudgetMB = 8704 }
        }
        if loadedVersion < 7 {
            upscaler = (backend == "metal" && (metalfx || framegen)) ? 7 : 6
        }
    }

    mutating func applyPreset(_ name: String) {
        preset = name
        if name == "balanced" {
            renderScale = 1.0
            upscaler = 6
            metalfx = false
            framegen = false
            skipPropSLOD = false
            skipGrassImposters = false
            skipDistantLights = false
            skipPedSLOD = false
            skipWeaponSLOD = false
        } else if name == "turbo" {
            renderScale = 0.50
            upscaler = (backend == "metal") ? 7 : 6
            metalfx = true
            skipPropSLOD = false
            skipGrassImposters = false
            skipDistantLights = false
            skipPedSLOD = false
            skipWeaponSLOD = true
        }
    }

    static func defaults(exe: String) -> LauncherSettings {
        var s = LauncherSettings()
        s.gameExePath = exe
        return s
    }
}

// MARK: - Helpers & Repo Discovery

private func posixPath(fromMaybeWine path: String) -> String {
    let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.count >= 2 && (trimmed.hasPrefix("Z:") || trimmed.hasPrefix("z:")) {
        let rest = String(trimmed.dropFirst(2)).replacingOccurrences(of: "\\", with: "/")
        return rest
    }
    return trimmed
}

private func resolveRepoRoot(overridePath: String?) -> URL {
    let fm = FileManager.default
    func isValid(_ dir: URL) -> Bool {
        fm.fileExists(atPath: dir.appendingPathComponent("play-m4.sh").path)
            || fm.fileExists(atPath: dir.appendingPathComponent(".victory-root").path)
    }

    if let ov = overridePath {
        let u = URL(fileURLWithPath: ov)
        if isValid(u) { return u }
    }
    if let res = Bundle.main.resourceURL {
        let hint = res.appendingPathComponent("repo-root.txt")
        if let raw = try? String(contentsOf: hint, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let u = URL(fileURLWithPath: trimmed)
                if isValid(u) { return u }
            }
        }
    }
    var cur = Bundle.main.bundleURL.deletingLastPathComponent()
    for _ in 0..<5 {
        if isValid(cur) { return cur }
        cur = cur.deletingLastPathComponent()
    }
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
    if isValid(cwd) { return cwd }
    return Bundle.main.bundleURL.deletingLastPathComponent()
}

private func findGameExe(inRepo repo: URL) -> String {
    let fm = FileManager.default
    let lastExe = repo.appendingPathComponent("target/.last-exe")
    if let raw = try? String(contentsOf: lastExe, encoding: .utf8) {
        let p = posixPath(fromMaybeWine: raw)
        if !p.isEmpty && fm.fileExists(atPath: p) { return p }
    }
    let candidates = [
        repo.appendingPathComponent("game_scarlett_master.exe"),
        repo.appendingPathComponent("GameScarlettMaster.exe"),
        repo.appendingPathComponent("Game/game_scarlett_master.exe"),
        repo.appendingPathComponent("Game/GameScarlettMaster.exe"),
        repo.deletingLastPathComponent().appendingPathComponent("Game/game_scarlett_master.exe"),
        repo.deletingLastPathComponent().appendingPathComponent("game_scarlett_master.exe"),
        URL(fileURLWithPath: "/Volumes/Workspace/Games/GTA.6/Game/game_scarlett_master.exe"),
    ]
    for c in candidates where fm.fileExists(atPath: c.path) {
        return c.path
    }
    return ""
}

private func findSplashImage(besideExe exePath: String) -> String? {
    guard !exePath.isEmpty else { return nil }
    let fm = FileManager.default
    let dir = URL(fileURLWithPath: posixPath(fromMaybeWine: exePath)).deletingLastPathComponent()
    guard fm.fileExists(atPath: dir.path) else { return nil }

    let cfgCandidates = ["MicrosoftGame.Config", "MicrosoftGame.config", "microsoftgame.config"]
    for cfgName in cfgCandidates {
        let cfgURL = dir.appendingPathComponent(cfgName)
        if let text = try? String(contentsOf: cfgURL, encoding: .utf8),
           let regex = try? NSRegularExpression(pattern: #"SplashScreenImage="([^"]+)""#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r = Range(match.range(at: 1), in: text)
        {
            let name = String(text[r]).replacingOccurrences(of: "\\", with: "/")
            let direct = dir.appendingPathComponent(name)
            if fm.fileExists(atPath: direct.path) { return direct.path }
            if let items = try? fm.contentsOfDirectory(atPath: dir.path) {
                let targetLower = name.lowercased()
                if let hit = items.first(where: { $0.lowercased() == targetLower }) {
                    return dir.appendingPathComponent(hit).path
                }
            }
        }
    }
    let fallback = dir.appendingPathComponent("xbs_splash.png")
    return fm.fileExists(atPath: fallback.path) ? fallback.path : nil
}

private func resolveCacheDir(repo: URL) -> URL {
    let fm = FileManager.default
    let users = repo.appendingPathComponent("target/wineprefix-play/drive_c/users")
    if let entries = try? fm.contentsOfDirectory(atPath: users.path) {
        for user in entries where user != "Public" {
            let candidate = users.appendingPathComponent(user).appendingPathComponent("AppData/Local/victory/cache")
            if fm.fileExists(atPath: candidate.path) { return candidate }
        }
    }
    return users.appendingPathComponent("crossover/AppData/Local/victory/cache")
}

private func hardwareSummary() -> String {
    var size: size_t = 0
    sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
    var cpu = "Apple Silicon"
    if size > 0 {
        var buf = [CChar](repeating: 0, count: size)
        if sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0) == 0 {
            let end = buf.firstIndex(of: 0) ?? buf.endIndex
            cpu = String(decoding: buf[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }
    var mem: UInt64 = 0
    var memSize = MemoryLayout<UInt64>.size
    sysctlbyname("hw.memsize", &mem, &memSize, nil, 0)
    let gb = mem / (1024 * 1024 * 1024)
    let cores = ProcessInfo.processInfo.processorCount
    return "\(cpu) · \(cores) cores · \(gb) GB RAM"
}

private struct CacheStats: Sendable {
    var containers: Int = 0
    var shaders: Int = 0
    var metal: Int = 0
    var earlyPipelines: Int = 0
    var knownBytes: UInt64 = 0
    var preloadUpToDate: Bool = false
}

private func collectCacheStats(cacheDir: URL) -> CacheStats {
    let fm = FileManager.default
    var stats = CacheStats()

    func countFiles(_ dir: URL, ext: String? = nil) -> Int {
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return 0
        }
        var count = 0
        for case let url as URL in e {
            if let rv = try? url.resourceValues(forKeys: [.isRegularFileKey]), rv.isRegularFile == true {
                if let ext = ext, url.pathExtension != ext { continue }
                count += 1
            }
        }
        return count
    }

    stats.containers = countFiles(cacheDir.appendingPathComponent("shader-containers"), ext: "bin")
    stats.shaders = countFiles(cacheDir.appendingPathComponent("shaders"))
    stats.metal = countFiles(cacheDir.appendingPathComponent("metal"), ext: "msc")

    let earlyURL = cacheDir.appendingPathComponent("pipelines/early-pipelines.txt")
    if let text = try? String(contentsOf: earlyURL, encoding: .utf8) {
        stats.earlyPipelines = text.split(separator: "\n", omittingEmptySubsequences: true).count
    }

    let knownPipe = cacheDir.appendingPathComponent("pipelines/known-pipelines.bin")
    let knownShad = cacheDir.appendingPathComponent("pipelines/known-shaders.bin")
    for u in [knownPipe, knownShad] {
        if let attrs = try? fm.attributesOfItem(atPath: u.path), let sz = attrs[.size] as? UInt64 {
            stats.knownBytes += sz
        }
    }

    let stateURL = cacheDir.appendingPathComponent("preload-state.txt")
    if let stateText = try? String(contentsOf: stateURL, encoding: .utf8) {
        stats.preloadUpToDate = stateText.contains("containers=\(stats.containers)")
    }
    return stats
}

// MARK: - Custom Views

@MainActor
private final class HeroBackgroundView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        if let img = image, img.size.width > 0, img.size.height > 0 {
            let br = bounds.width / max(bounds.height, 1)
            let ir = img.size.width / img.size.height
            var r = bounds
            if ir > br {
                let w = bounds.height * ir
                r = NSRect(x: (bounds.width - w) * 0.5, y: 0, width: w, height: bounds.height)
            } else {
                let h = bounds.width / max(ir, 0.001)
                r = NSRect(x: 0, y: (bounds.height - h) * 0.42, width: bounds.width, height: h)
            }
            img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else {
            let colors = [
                NSColor(calibratedRed: 0.16, green: 0.05, blue: 0.25, alpha: 1.0).cgColor,
                NSColor(calibratedRed: 0.08, green: 0.03, blue: 0.14, alpha: 1.0).cgColor,
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: bounds.height), end: CGPoint(x: bounds.width, y: 0), options: [])
            }
        }

        // Scrim for legible hero copy.
        let scrim = [
            NSColor(calibratedRed: 0.07, green: 0.03, blue: 0.12, alpha: 0.96).cgColor,
            NSColor(calibratedRed: 0.07, green: 0.03, blue: 0.12, alpha: 0.72).cgColor,
            NSColor(calibratedRed: 0.07, green: 0.03, blue: 0.12, alpha: 0.45).cgColor,
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: scrim, locations: [0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: bounds.height), options: [])
        }
    }
}

@MainActor
private final class ViceAccentButton: NSButton {
    var gradientColors: [CGColor] = [
        NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.58, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 1.0, green: 0.58, blue: 0.22, alpha: 1.0).cgColor,
    ] {
        didSet {
            gradLayer.colors = gradientColors
        }
    }

    private let gradLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.masksToBounds = true
        gradLayer.colors = gradientColors
        gradLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.insertSublayer(gradLayer, at: 0)
        font = NSFont.systemFont(ofSize: 13.5, weight: .bold)
        contentTintColor = .white
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradLayer.frame = bounds
        CATransaction.commit()
    }
}

private func makeCard() -> NSBox {
    let box = NSBox()
    box.boxType = .custom
    box.isTransparent = false
    box.cornerRadius = 10
    box.borderWidth = 1
    box.borderColor = NSColor(white: 1.0, alpha: 0.10)
    box.fillColor = NSColor(calibratedRed: 0.12, green: 0.08, blue: 0.18, alpha: 0.86)
    box.titlePosition = .noTitle
    box.contentViewMargins = NSSize(width: 14, height: 12)
    return box
}

private func sectionHeader(_ title: String) -> NSTextField {
    let lbl = NSTextField(labelWithString: title)
    lbl.font = NSFont.systemFont(ofSize: 13, weight: .bold)
    lbl.textColor = NSColor(calibratedRed: 1.0, green: 0.65, blue: 0.80, alpha: 1.0)
    return lbl
}

private func fieldLabel(_ text: String) -> NSTextField {
    let lbl = NSTextField(labelWithString: text)
    lbl.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    lbl.textColor = NSColor(white: 0.90, alpha: 1.0)
    return lbl
}

private func hintLabel(_ text: String) -> NSTextField {
    let lbl = NSTextField(labelWithString: text)
    lbl.font = NSFont.systemFont(ofSize: 11, weight: .regular)
    lbl.textColor = NSColor(white: 0.65, alpha: 1.0)
    return lbl
}

// MARK: - Main Controller

@MainActor
private final class LauncherController: NSObject, NSApplicationDelegate {
    private let repoRoot: URL
    private let settingsURL: URL
    private let smokeTest: Bool

    private var settings: LauncherSettings
    private var isApplyingUI = false

    private var window: NSWindow!
    private var heroView: HeroBackgroundView!
    private var exeLabel: NSTextField!
    private var hwLabel: NSTextField!
    private var heroStatsLabel: NSTextField!
    private var tabs: NSTabView!

    // Settings controls
    private var backendSeg: NSSegmentedControl!
    private var presetSeg: NSSegmentedControl!
    private var renderScaleSlider: NSSlider!
    private var renderScaleValue: NSTextField!
    private var cbUpscaler: NSButton!
    private var fpsLimitPopup: NSPopUpButton!
    private var budgetSlider: NSSlider!
    private var budgetValue: NSTextField!

    private var cbInplace: NSButton!
    private var cbHeapWorker: NSButton!
    private var cbAsyncCompute: NSButton!
    private var cbAsyncPresent: NSButton!
    private var cbWritableAlias: NSButton!
    private var cbUavSizeFix: NSButton!
    private var cbSkipBink: NSButton!
    private var cbPinCores: NSButton!
    private var cbPipelineArchive: NSButton!
    private var cbGpuHeaps: NSButton!
    private var cbFlight1: NSButton!
    private var cbTextureBack: NSButton!
    private var cbRosettaCpuOpt: NSButton!
    private var cbFrameGen: NSButton!
    private var cbShowHud: NSButton!

    private var cbSkipProp: NSButton!
    private var cbSkipGrass: NSButton!
    private var cbSkipLights: NSButton!
    private var cbSkipPed: NSButton!
    private var cbSkipWeapon: NSButton!

    private var extraArgsField: NSTextField!

    // Preload & Cache controls
    private var cacheStatsText: NSTextField!
    private var cbPreloadBeforeLaunch: NSButton!
    private var cbShowSplash: NSButton!
    private var cbRecordBook: NSButton!
    private var btnFastPreload: NSButton!
    private var btnDeepWarm: NSButton!

    // Console
    private var consoleView: NSTextView!

    // Footer
    private var footerBar: NSProgressIndicator!
    private var footerStatus: NSTextField!
    private var btnFooterPreload: NSButton!
    private var btnPlayStop: ViceAccentButton!

    // Process state
    private var activeProcess: Process?
    private var activeKind: String = "" // "play" | "preload"
    private var runLogHandle: FileHandle?
    private var runLogBytes: Int = 0
    private let runLogCapBytes: Int = 16 * 1024 * 1024

    init(repoRoot: URL, smokeTest: Bool) {
        self.repoRoot = repoRoot
        self.smokeTest = smokeTest
        let macosTarget = repoRoot.appendingPathComponent("target/macos")
        try? FileManager.default.createDirectory(at: macosTarget, withIntermediateDirectories: true)
        self.settingsURL = macosTarget.appendingPathComponent("launcher-settings.json")

        let detectedExe = findGameExe(inRepo: repoRoot)
        if let data = try? Data(contentsOf: settingsURL),
           var loaded = try? JSONDecoder().decode(LauncherSettings.self, from: data)
        {
            if loaded.gameExePath.isEmpty || !FileManager.default.fileExists(atPath: posixPath(fromMaybeWine: loaded.gameExePath)) {
                loaded.gameExePath = detectedExe
            }
            self.settings = loaded
        } else {
            self.settings = LauncherSettings.defaults(exe: detectedExe)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        buildMenu()
        buildUI()
        syncControlsFromSettings()
        refreshCacheStats()

        if smokeTest {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NSApp.terminate(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopRunningProcess()
    }

    private func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit VIctory Launcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = menu
    }

    private func buildUI() {
        let rect = NSRect(x: 0, y: 0, width: 960, height: 700)
        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "VIctory Launcher — GTA VI (Apple Silicon)"
        window.minSize = NSSize(width: 860, height: 600)
        window.backgroundColor = NSColor(calibratedRed: 0.07, green: 0.04, blue: 0.11, alpha: 1.0)
        window.center()

        let root = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = root

        // 1. Hero Header
        heroView = HeroBackgroundView()
        heroView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(heroView)

        let titleLbl = NSTextField(labelWithString: "VIctory Launcher")
        titleLbl.font = NSFont.systemFont(ofSize: 25, weight: .heavy)
        titleLbl.textColor = .white
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        let subLbl = NSTextField(labelWithString: "GTA VI · Apple Silicon Metal Series S Edition")
        subLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        subLbl.textColor = NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.85, alpha: 0.95)
        subLbl.translatesAutoresizingMaskIntoConstraints = false

        hwLabel = NSTextField(labelWithString: hardwareSummary())
        hwLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        hwLabel.textColor = NSColor(white: 0.82, alpha: 0.92)
        hwLabel.translatesAutoresizingMaskIntoConstraints = false

        heroStatsLabel = NSTextField(labelWithString: "")
        heroStatsLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        heroStatsLabel.textColor = NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.56, alpha: 0.95)
        heroStatsLabel.translatesAutoresizingMaskIntoConstraints = false

        exeLabel = NSTextField(labelWithString: "No game executable selected")
        exeLabel.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        exeLabel.textColor = NSColor(white: 0.92, alpha: 1.0)
        exeLabel.lineBreakMode = .byTruncatingMiddle
        exeLabel.translatesAutoresizingMaskIntoConstraints = false

        let chooseBtn = NSButton(title: "Choose Game…", target: self, action: #selector(onChooseGame))
        chooseBtn.bezelStyle = .rounded
        chooseBtn.translatesAutoresizingMaskIntoConstraints = false

        for v in [titleLbl, subLbl, hwLabel!, heroStatsLabel!, exeLabel!, chooseBtn] as [NSView] {
            heroView.addSubview(v)
        }

        // 2. Tabs
        tabs = NSTabView()
        tabs.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(tabs)

        let tabSettings = NSTabViewItem(identifier: "settings")
        tabSettings.label = "Settings"
        tabSettings.view = buildSettingsTab()
        tabs.addTabViewItem(tabSettings)

        let tabPreload = NSTabViewItem(identifier: "preload")
        tabPreload.label = "Preload & Cache"
        tabPreload.view = buildPreloadTab()
        tabs.addTabViewItem(tabPreload)

        let tabConsole = NSTabViewItem(identifier: "console")
        tabConsole.label = "Live Console"
        tabConsole.view = buildConsoleTab()
        tabs.addTabViewItem(tabConsole)

        // 3. Footer bar
        let footer = NSView()
        footer.wantsLayer = true
        footer.layer?.backgroundColor = NSColor(calibratedRed: 0.10, green: 0.06, blue: 0.16, alpha: 1.0).cgColor
        footer.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(footer)

        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(sep)

        footerStatus = NSTextField(labelWithString: "Ready to launch")
        footerStatus.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        footerStatus.textColor = NSColor(white: 0.88, alpha: 1.0)
        footerStatus.lineBreakMode = .byTruncatingTail
        footerStatus.translatesAutoresizingMaskIntoConstraints = false

        footerBar = NSProgressIndicator()
        footerBar.style = .bar
        footerBar.isIndeterminate = false
        footerBar.minValue = 0
        footerBar.maxValue = 1
        footerBar.doubleValue = 0
        footerBar.translatesAutoresizingMaskIntoConstraints = false

        btnFooterPreload = NSButton(title: "Preload Shaders", target: self, action: #selector(onFastPreload))
        btnFooterPreload.bezelStyle = .rounded
        btnFooterPreload.controlSize = .large
        btnFooterPreload.translatesAutoresizingMaskIntoConstraints = false

        btnPlayStop = ViceAccentButton(frame: .zero)
        btnPlayStop.title = "Play GTA VI"
        btnPlayStop.target = self
        btnPlayStop.action = #selector(onPlayOrStop)
        btnPlayStop.translatesAutoresizingMaskIntoConstraints = false

        for v in [footerStatus!, footerBar!, btnFooterPreload!, btnPlayStop!] as [NSView] {
            footer.addSubview(v)
        }

        NSLayoutConstraint.activate([
            heroView.topAnchor.constraint(equalTo: root.topAnchor),
            heroView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            heroView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            heroView.heightAnchor.constraint(equalToConstant: 158),

            titleLbl.topAnchor.constraint(equalTo: heroView.topAnchor, constant: 18),
            titleLbl.leadingAnchor.constraint(equalTo: heroView.leadingAnchor, constant: 24),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 3),
            subLbl.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),

            hwLabel.topAnchor.constraint(equalTo: heroView.topAnchor, constant: 22),
            hwLabel.trailingAnchor.constraint(equalTo: heroView.trailingAnchor, constant: -24),

            heroStatsLabel.topAnchor.constraint(equalTo: hwLabel.bottomAnchor, constant: 4),
            heroStatsLabel.trailingAnchor.constraint(equalTo: hwLabel.trailingAnchor),

            chooseBtn.bottomAnchor.constraint(equalTo: heroView.bottomAnchor, constant: -14),
            chooseBtn.trailingAnchor.constraint(equalTo: heroView.trailingAnchor, constant: -24),
            chooseBtn.widthAnchor.constraint(equalToConstant: 132),

            exeLabel.centerYAnchor.constraint(equalTo: chooseBtn.centerYAnchor),
            exeLabel.leadingAnchor.constraint(equalTo: heroView.leadingAnchor, constant: 24),
            exeLabel.trailingAnchor.constraint(equalTo: chooseBtn.leadingAnchor, constant: -12),

            tabs.topAnchor.constraint(equalTo: heroView.bottomAnchor, constant: 10),
            tabs.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            tabs.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 66),

            sep.topAnchor.constraint(equalTo: footer.topAnchor),
            sep.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: footer.trailingAnchor),

            footerStatus.topAnchor.constraint(equalTo: footer.topAnchor, constant: 11),
            footerStatus.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 20),
            footerStatus.trailingAnchor.constraint(equalTo: btnFooterPreload.leadingAnchor, constant: -16),

            footerBar.topAnchor.constraint(equalTo: footerStatus.bottomAnchor, constant: 6),
            footerBar.leadingAnchor.constraint(equalTo: footerStatus.leadingAnchor),
            footerBar.trailingAnchor.constraint(equalTo: footerStatus.trailingAnchor),

            btnPlayStop.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            btnPlayStop.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -20),
            btnPlayStop.widthAnchor.constraint(equalToConstant: 148),
            btnPlayStop.heightAnchor.constraint(equalToConstant: 36),

            btnFooterPreload.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            btnFooterPreload.trailingAnchor.constraint(equalTo: btnPlayStop.leadingAnchor, constant: -10),
        ])

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildSettingsTab() -> NSView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false

        let doc = NSView()
        doc.translatesAutoresizingMaskIntoConstraints = false

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 16, right: 12)
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        // Card 1: Graphics & Preset
        let gfxCard = makeCard()
        let gfxStack = NSStackView()
        gfxStack.orientation = .vertical
        gfxStack.alignment = .leading
        gfxStack.spacing = 10

        gfxStack.addArrangedSubview(sectionHeader("Graphics & Resolution"))

        backendSeg = NSSegmentedControl(labels: ["Apple Metal (Recommended)", "D3DMetal"], trackingMode: .selectOne, target: self, action: #selector(onSettingChanged))
        presetSeg = NSSegmentedControl(labels: ["Balanced (720p)", "Turbo (Open World)", "Custom"], trackingMode: .selectOne, target: self, action: #selector(onPresetSelected))

        renderScaleSlider = NSSlider(value: 1.0, minValue: 0.40, maxValue: 1.0, target: self, action: #selector(onSliderOrSlodChanged))
        renderScaleSlider.numberOfTickMarks = 13
        renderScaleSlider.allowsTickMarkValuesOnly = true
        renderScaleValue = NSTextField(labelWithString: "1.00x (1280x720)")
        renderScaleValue.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)

        cbUpscaler = check("Apple MetalFX Upscaler (Off = Native 720p, On = MetalFX 0.70x → 720p)", action: #selector(onUpscalerToggled))

        fpsLimitPopup = NSPopUpButton()
        fpsLimitPopup.addItems(withTitles: [
            "30 — Console Default (30 FPS)",
            "60 — 60 FPS Target",
            "120 — 120 FPS Target",
            "Unlimited — Unlock FPS",
        ])
        fpsLimitPopup.target = self
        fpsLimitPopup.action = #selector(onSettingChanged)

        budgetSlider = NSSlider(value: 8704, minValue: 4096, maxValue: 12288, target: self, action: #selector(onSettingChanged))
        budgetSlider.numberOfTickMarks = 17
        budgetSlider.allowsTickMarkValuesOnly = true
        budgetValue = NSTextField(labelWithString: "8704 MB")
        budgetValue.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)

        gfxStack.addArrangedSubview(row(label: "Graphics Host", control: backendSeg))
        gfxStack.addArrangedSubview(row(label: "Performance Preset", control: presetSeg))
        gfxStack.addArrangedSubview(row(label: "Render Scale", control: renderScaleSlider, trailing: renderScaleValue))
        gfxStack.addArrangedSubview(row(label: "Upscaler Profile", control: cbUpscaler))
        gfxStack.addArrangedSubview(row(label: "Frame Rate Cap", control: fpsLimitPopup))
        gfxStack.addArrangedSubview(row(label: "GPU Memory Budget", control: budgetSlider, trailing: budgetValue))
        gfxCard.contentView = gfxStack

        // Card 2: Metal Engine Optimizations
        let optCard = makeCard()
        let optStack = NSStackView()
        optStack.orientation = .vertical
        optStack.alignment = .leading
        optStack.spacing = 6
        optStack.addArrangedSubview(sectionHeader("Metal Host & CPU Optimizations"))

        cbInplace = check("In-Place Zero-Copy Buffers (VICTORY_INPLACE_BUFFERS — cuts buffer copies ~70%)", action: #selector(onSettingChanged))
        cbHeapWorker = check("Async Bindless Texture Detiling Worker (VICTORY_HEAP_WORKER)", action: #selector(onSettingChanged))
        cbAsyncCompute = check("Async Compute Queue (VICTORY_ASYNC_COMPUTE — off recommended on M4: +90% 1% low & -750 MB VRAM)", action: #selector(onSettingChanged))
        cbAsyncPresent = check("Async Present Overlap (VICTORY_D3D12_ASYNC_PRESENT — 0.1 ms present wait)", action: #selector(onSettingChanged))
        cbWritableAlias = check("Writable Buffer Aliasing (VICTORY_D3D12_WRITABLE_ALIAS)", action: #selector(onSettingChanged))
        cbUavSizeFix = check("Smooth Blocky Sun Shadows (VICTORY_UAV_SIZE_LEVEL0=07f451a14b13fecb)", action: #selector(onSettingChanged))
        cbPinCores = check("Pin Submit Thread to Performance Cores (VICTORY_CORES=auto)", action: #selector(onSettingChanged))
        cbPipelineArchive = check("Persistent Metal Pipeline Archive (MTLBinaryArchive — faster warm start)", action: #selector(onSettingChanged))
        cbGpuHeaps = check("GPU Descriptor Heaps (VICTORY_GPU_HEAPS — smoother 1% low & -430 MB VRAM)", action: #selector(onSettingChanged))
        cbFlight1 = check("Flight-1 GPU Overlap (VICTORY_FLIGHT1 — cuts p99 spikes nearly in half)", action: #selector(onSettingChanged))
        cbTextureBack = check("Ocean & Water Buoyancy Readback (VICTORY_TEXTURE_BACK — prevents boats from sinking)", action: #selector(onSettingChanged))
        cbRosettaCpuOpt = check("Rosetta AMD Patch, Fence Wake & Host QoS (VICTORY_PATCH_AMD / HOST_QOS / APU_THREAD)", action: #selector(onSettingChanged))
        cbFrameGen = check("MetalFX Frame Generation (VICTORY_FRAMEGEN — 2.00x ~20 FPS on M4, forces MetalFX)", action: #selector(onSettingChanged))
        cbShowHud = check("In-Game Debug HUD on Startup (VICTORY_HUD — F1 toggles anytime in game)", action: #selector(onSettingChanged))
        cbSkipBink = check("Skip Bink Intro Movies (VICTORY_SKIP_BINK — faster boot)", action: #selector(onSettingChanged))

        for b in [
            cbInplace!, cbHeapWorker!, cbAsyncCompute!, cbAsyncPresent!, cbWritableAlias!, cbUavSizeFix!,
            cbPinCores!, cbPipelineArchive!, cbGpuHeaps!, cbFlight1!,
            cbTextureBack!, cbRosettaCpuOpt!, cbFrameGen!, cbShowHud!, cbSkipBink!,
        ] {
            optStack.addArrangedSubview(b)
        }
        optCard.contentView = optStack

        // Card 3: Open-World SLOD Skips
        let slodCard = makeCard()
        let slodStack = NSStackView()
        slodStack.orientation = .vertical
        slodStack.alignment = .leading
        slodStack.spacing = 6
        slodStack.addArrangedSubview(sectionHeader("Open-World Distance & SLOD Skips (Turbo Options)"))
        slodStack.addArrangedSubview(hintLabel("Enable these to reduce draw-call load in dense open-world areas."))

        cbSkipProp = check("Skip Distant Prop SLOD (VICTORY_SKIP_PROP_SLOD)", action: #selector(onSliderOrSlodChanged))
        cbSkipGrass = check("Skip Grass Imposters (VICTORY_SKIP_GRASS_IMPOSTERS)", action: #selector(onSliderOrSlodChanged))
        cbSkipLights = check("Skip Distant Lights (VICTORY_SKIP_DISTANT_LIGHTS)", action: #selector(onSliderOrSlodChanged))
        cbSkipPed = check("Skip Distant Pedestrian SLOD (VICTORY_SKIP_PED_SLOD)", action: #selector(onSliderOrSlodChanged))
        cbSkipWeapon = check("Skip Distant Weapon SLOD (VICTORY_SKIP_WEAPON_SLOD)", action: #selector(onSliderOrSlodChanged))

        for b in [cbSkipProp!, cbSkipGrass!, cbSkipLights!, cbSkipPed!, cbSkipWeapon!] {
            slodStack.addArrangedSubview(b)
        }
        slodCard.contentView = slodStack

        // Card 4: Extra Arguments & Reset
        let advCard = makeCard()
        let advStack = NSStackView()
        advStack.orientation = .vertical
        advStack.alignment = .leading
        advStack.spacing = 8
        advStack.addArrangedSubview(sectionHeader("Advanced"))
        extraArgsField = NSTextField()
        extraArgsField.placeholderString = "Optional extra args passed to victory.exe (e.g. --log-level debug)"
        extraArgsField.target = self
        extraArgsField.action = #selector(onSettingChanged)
        let resetBtn = NSButton(title: "Reset to M4 16 GB Defaults", target: self, action: #selector(onResetDefaults))
        resetBtn.bezelStyle = .rounded

        advStack.addArrangedSubview(row(label: "Extra CLI Args", control: extraArgsField))
        advStack.addArrangedSubview(resetBtn)
        advCard.contentView = advStack

        for card in [gfxCard, optCard, slodCard, advCard] {
            mainStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: mainStack.widthAnchor, constant: -24).isActive = true
        }

        doc.addSubview(mainStack)
        scroll.documentView = doc

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: doc.topAnchor),
            mainStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            mainStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
            doc.widthAnchor.constraint(equalTo: scroll.widthAnchor),
        ])
        return scroll
    }

    private func buildPreloadTab() -> NSView {
        let container = NSView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let statsCard = makeCard()
        let statsStack = NSStackView()
        statsStack.orientation = .vertical
        statsStack.alignment = .leading
        statsStack.spacing = 6
        statsStack.addArrangedSubview(sectionHeader("Shader & Metal Cache Status"))
        cacheStatsText = NSTextField(labelWithString: "Loading...")
        cacheStatsText.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        cacheStatsText.maximumNumberOfLines = 6
        let refreshBtn = NSButton(title: "Refresh Stats", target: self, action: #selector(onRefreshStats))
        refreshBtn.bezelStyle = .rounded
        statsStack.addArrangedSubview(cacheStatsText)
        statsStack.addArrangedSubview(refreshBtn)
        statsCard.contentView = statsStack

        let optCard = makeCard()
        let optStack = NSStackView()
        optStack.orientation = .vertical
        optStack.alignment = .leading
        optStack.spacing = 7
        optStack.addArrangedSubview(sectionHeader("Preload Behavior"))
        cbPreloadBeforeLaunch = check("Fast shader preload before Play (~0.2 s skip when up to date)", action: #selector(onSettingChanged))
        cbShowSplash = check("Show splash progress window during launch preload", action: #selector(onSettingChanged))
        cbRecordBook = check("Record Pipeline Book during gameplay (VICTORY_PIPELINE_BOOK=1 — can slow boot on large books)", action: #selector(onSettingChanged))
        for b in [cbPreloadBeforeLaunch!, cbShowSplash!, cbRecordBook!] {
            optStack.addArrangedSubview(b)
        }
        optCard.contentView = optStack

        let actionsCard = makeCard()
        let actionsStack = NSStackView()
        actionsStack.orientation = .vertical
        actionsStack.alignment = .leading
        actionsStack.spacing = 8
        actionsStack.addArrangedSubview(sectionHeader("Cache Actions"))
        actionsStack.addArrangedSubview(hintLabel("Fast Preload translates new DXIL containers & warms RAM (~5 s). Deep Warm compiles Metal pipelines (several minutes)."))

        let row1 = NSStackView()
        row1.orientation = .horizontal
        row1.spacing = 10
        btnFastPreload = NSButton(title: "Fast Preload Shaders", target: self, action: #selector(onFastPreload))
        btnFastPreload.bezelStyle = .rounded
        btnDeepWarm = NSButton(title: "Deep Warm Metal Pipelines", target: self, action: #selector(onDeepWarm))
        btnDeepWarm.bezelStyle = .rounded
        row1.addArrangedSubview(btnFastPreload)
        row1.addArrangedSubview(btnDeepWarm)

        let row2 = NSStackView()
        row2.orientation = .horizontal
        row2.spacing = 10
        let openCacheBtn = NSButton(title: "Open Cache Folder", target: self, action: #selector(onOpenCache))
        openCacheBtn.bezelStyle = .rounded
        let clearStampBtn = NSButton(title: "Reset Preload Stamp", target: self, action: #selector(onClearStamp))
        clearStampBtn.bezelStyle = .rounded
        let clearBookBtn = NSButton(title: "Clear Pipeline Book (Fix Slow Boot)", target: self, action: #selector(onClearBook))
        clearBookBtn.bezelStyle = .rounded
        row2.addArrangedSubview(openCacheBtn)
        row2.addArrangedSubview(clearStampBtn)
        row2.addArrangedSubview(clearBookBtn)

        actionsStack.addArrangedSubview(row1)
        actionsStack.addArrangedSubview(row2)
        actionsCard.contentView = actionsStack

        for card in [statsCard, optCard, actionsCard] {
            stack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        }

        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        return container
    }

    private func buildConsoleTab() -> NSView {
        let container = NSView()

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        consoleView = NSTextView()
        consoleView.isEditable = false
        consoleView.isSelectable = true
        consoleView.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.03, blue: 0.08, alpha: 1.0)
        consoleView.textColor = NSColor(white: 0.90, alpha: 1.0)
        consoleView.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        consoleView.autoresizingMask = [.width]
        scroll.documentView = consoleView

        let copyBtn = NSButton(title: "Copy Log", target: self, action: #selector(onCopyLog))
        copyBtn.bezelStyle = .rounded
        copyBtn.translatesAutoresizingMaskIntoConstraints = false

        let clearBtn = NSButton(title: "Clear", target: self, action: #selector(onClearLog))
        clearBtn.bezelStyle = .rounded
        clearBtn.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(scroll)
        container.addSubview(copyBtn)
        container.addSubview(clearBtn)

        NSLayoutConstraint.activate([
            clearBtn.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            clearBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            copyBtn.centerYAnchor.constraint(equalTo: clearBtn.centerYAnchor),
            copyBtn.trailingAnchor.constraint(equalTo: clearBtn.leadingAnchor, constant: -8),

            scroll.topAnchor.constraint(equalTo: clearBtn.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
        ])
        return container
    }

    private func check(_ title: String, action: Selector) -> NSButton {
        let b = NSButton(checkboxWithTitle: title, target: self, action: action)
        b.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        return b
    }

    private func row(label: String, control: NSView, trailing: NSTextField? = nil) -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.spacing = 12
        container.alignment = .centerY

        let lbl = fieldLabel(label)
        lbl.widthAnchor.constraint(equalToConstant: 155).isActive = true
        container.addArrangedSubview(lbl)
        container.addArrangedSubview(control)
        control.widthAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true
        if let tr = trailing {
            tr.widthAnchor.constraint(equalToConstant: 145).isActive = true
            container.addArrangedSubview(tr)
        }
        return container
    }

    // MARK: - Sync & Persistence

    private func syncControlsFromSettings() {
        isApplyingUI = true
        defer { isApplyingUI = false }

        exeLabel.stringValue = settings.gameExePath.isEmpty ? "No game_scarlett_master.exe selected — click Choose Game…" : settings.gameExePath
        if let splash = findSplashImage(besideExe: settings.gameExePath) {
            heroView.image = NSImage(contentsOfFile: splash)
        } else {
            heroView.image = nil
        }

        backendSeg.selectedSegment = (settings.backend == "d3d12") ? 1 : 0
        switch settings.preset {
        case "turbo": presetSeg.selectedSegment = 1
        case "custom": presetSeg.selectedSegment = 2
        default: presetSeg.selectedSegment = 0
        }

        renderScaleSlider.doubleValue = settings.renderScale
        updateScaleLabel()

        cbUpscaler.state = settings.metalfx ? .on : .off
        cbUpscaler.isEnabled = (settings.backend == "metal")

        switch settings.fpsLimit {
        case "60": fpsLimitPopup.selectItem(at: 1)
        case "120": fpsLimitPopup.selectItem(at: 2)
        case "unlimited": fpsLimitPopup.selectItem(at: 3)
        default: fpsLimitPopup.selectItem(at: 0)
        }

        budgetSlider.doubleValue = Double(settings.gpuBudgetMB)
        budgetValue.stringValue = "\(settings.gpuBudgetMB) MB"

        cbInplace.state = settings.inplaceBuffers ? .on : .off
        cbHeapWorker.state = settings.heapWorker ? .on : .off
        cbAsyncCompute.state = settings.asyncCompute ? .on : .off
        cbAsyncPresent.state = settings.asyncPresent ? .on : .off
        cbWritableAlias.state = settings.writableAlias ? .on : .off
        cbUavSizeFix.state = settings.uavSizeFix ? .on : .off
        cbPinCores.state = settings.pinCores ? .on : .off
        cbPipelineArchive.state = settings.pipelineArchive ? .on : .off
        cbGpuHeaps.state = settings.gpuHeaps ? .on : .off
        cbFlight1.state = settings.flight1 ? .on : .off
        cbTextureBack.state = settings.textureBack ? .on : .off
        cbRosettaCpuOpt.state = settings.rosettaCpuOpt ? .on : .off
        cbFrameGen.state = settings.framegen ? .on : .off
        cbShowHud.state = settings.showHud ? .on : .off
        cbSkipBink.state = settings.skipBink ? .on : .off

        cbSkipProp.state = settings.skipPropSLOD ? .on : .off
        cbSkipGrass.state = settings.skipGrassImposters ? .on : .off
        cbSkipLights.state = settings.skipDistantLights ? .on : .off
        cbSkipPed.state = settings.skipPedSLOD ? .on : .off
        cbSkipWeapon.state = settings.skipWeaponSLOD ? .on : .off

        extraArgsField.stringValue = settings.extraArgs
        cbPreloadBeforeLaunch.state = settings.preloadBeforeLaunch ? .on : .off
        cbShowSplash.state = settings.showSplashUI ? .on : .off
        cbRecordBook.state = settings.recordPipelineBook ? .on : .off
    }

    private func updateScaleLabel() {
        let scale = (renderScaleSlider.doubleValue * 20).rounded() / 20.0
        let w = Int((1280.0 * scale).rounded())
        let h = Int((720.0 * scale).rounded())
        renderScaleValue.stringValue = String(format: "%.2fx (%dx%d)", scale, w, h)
    }

    private func readControlsToSettings() {
        settings.backend = (backendSeg.selectedSegment == 1) ? "d3d12" : "metal"
        settings.renderScale = (renderScaleSlider.doubleValue * 20).rounded() / 20.0
        settings.metalfx = (cbUpscaler.state == .on)
        settings.framegen = (cbFrameGen.state == .on)
        settings.upscaler = (settings.backend == "metal" && (settings.metalfx || settings.framegen)) ? 7 : 6
        switch fpsLimitPopup.indexOfSelectedItem {
        case 1: settings.fpsLimit = "60"
        case 2: settings.fpsLimit = "120"
        case 3: settings.fpsLimit = "unlimited"
        default: settings.fpsLimit = "30"
        }
        settings.gpuBudgetMB = Int((budgetSlider.doubleValue / 512.0).rounded() * 512.0)

        settings.inplaceBuffers = (cbInplace.state == .on)
        settings.heapWorker = (cbHeapWorker.state == .on)
        settings.asyncCompute = (cbAsyncCompute.state == .on)
        settings.asyncPresent = (cbAsyncPresent.state == .on)
        settings.writableAlias = (cbWritableAlias.state == .on)
        settings.uavSizeFix = (cbUavSizeFix.state == .on)
        settings.pinCores = (cbPinCores.state == .on)
        settings.pipelineArchive = (cbPipelineArchive.state == .on)
        settings.gpuHeaps = (cbGpuHeaps.state == .on)
        settings.flight1 = (cbFlight1.state == .on)
        settings.textureBack = (cbTextureBack.state == .on)
        settings.rosettaCpuOpt = (cbRosettaCpuOpt.state == .on)
        settings.framegen = (cbFrameGen.state == .on)
        settings.showHud = (cbShowHud.state == .on)
        settings.skipBink = (cbSkipBink.state == .on)

        settings.skipPropSLOD = (cbSkipProp.state == .on)
        settings.skipGrassImposters = (cbSkipGrass.state == .on)
        settings.skipDistantLights = (cbSkipLights.state == .on)
        settings.skipPedSLOD = (cbSkipPed.state == .on)
        settings.skipWeaponSLOD = (cbSkipWeapon.state == .on)

        settings.extraArgs = extraArgsField.stringValue
        settings.preloadBeforeLaunch = (cbPreloadBeforeLaunch.state == .on)
        settings.showSplashUI = (cbShowSplash.state == .on)
        settings.recordPipelineBook = (cbRecordBook.state == .on)

        saveSettings()
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: settingsURL)
        }
        if !settings.gameExePath.isEmpty {
            let lastExe = repoRoot.appendingPathComponent("target/.last-exe")
            let win = "Z:" + settings.gameExePath.replacingOccurrences(of: "/", with: "\\")
            try? (win + "\n").write(to: lastExe, atomically: true, encoding: .utf8)
        }
    }

    private func refreshCacheStats() {
        let cache = resolveCacheDir(repo: repoRoot)
        let stats = collectCacheStats(cacheDir: cache)
        let knownMB = Double(stats.knownBytes) / (1024.0 * 1024.0)
        heroStatsLabel.stringValue = "Shaders: \(stats.shaders) · Metal: \(stats.metal) · Early PSOs: \(stats.earlyPipelines)"
        cacheStatsText.stringValue = """
        Cache Folder:     \(cache.path)
        DXBC Containers:  \(stats.containers)   |   Translated DXIL: \(stats.shaders)
        Metal (.msc):     \(stats.metal)   |   Early Pipelines:  \(stats.earlyPipelines)
        Pipeline Book:    \(String(format: "%.1f MB", knownMB)) (\(stats.knownBytes > 0 ? "recorded — can be cleaned if boot is slow" : "off / clean"))
        Fast Preload:     \(stats.preloadUpToDate ? "Up to date (<0.2s skip)" : "New shaders ready to preload")
        """
    }

    private func appendLog(_ text: String) {
        if let handle = runLogHandle, runLogBytes < runLogCapBytes, let data = text.data(using: .utf8) {
            let remaining = runLogCapBytes - runLogBytes
            if data.count <= remaining {
                try? handle.write(contentsOf: data)
                runLogBytes += data.count
            } else if remaining > 0 {
                try? handle.write(contentsOf: data.prefix(remaining))
                runLogBytes += remaining
            }
        }
        guard let storage = consoleView.textStorage else { return }
        let maxConsoleChars = 128_000
        let trimChars = 64_000
        if storage.length > maxConsoleChars {
            let ns = storage.string as NSString
            let searchStart = min(trimChars, ns.length)
            let nl = ns.range(of: "\n", options: [], range: NSRange(location: searchStart, length: ns.length - searchStart))
            let deleteLen = (nl.location != NSNotFound) ? (nl.location + 1) : searchStart
            if deleteLen > 0 && deleteLen <= storage.length {
                storage.deleteCharacters(in: NSRange(location: 0, length: deleteLen))
            }
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor(white: 0.90, alpha: 1.0),
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
        ]
        storage.append(NSAttributedString(string: text, attributes: attrs))
        consoleView.scrollToEndOfDocument(nil)
    }

    // MARK: - Actions

    @objc private func onChooseGame() {
        let panel = NSOpenPanel()
        panel.title = "Select GTA VI folder or game_scarlett_master.exe"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue {
                for name in ["game_scarlett_master.exe", "GameScarlettMaster.exe"] {
                    let cand = url.appendingPathComponent(name)
                    if FileManager.default.fileExists(atPath: cand.path) {
                        settings.gameExePath = cand.path
                        break
                    }
                }
            } else {
                settings.gameExePath = url.path
            }
            saveSettings()
            syncControlsFromSettings()
        }
    }

    @objc private func onPresetSelected() {
        guard !isApplyingUI else { return }
        switch presetSeg.selectedSegment {
        case 0: settings.applyPreset("balanced")
        case 1: settings.applyPreset("turbo")
        default: settings.preset = "custom"
        }
        saveSettings()
        syncControlsFromSettings()
    }

    @objc private func onUpscalerToggled() {
        guard !isApplyingUI else { return }
        settings.metalfx = (cbUpscaler.state == .on)
        if settings.metalfx {
            if settings.renderScale >= 0.99 {
                settings.renderScale = 0.70
            }
        } else if !settings.framegen {
            settings.renderScale = 1.0
        }
        settings.upscaler = (settings.backend == "metal" && (settings.metalfx || settings.framegen)) ? 7 : 6
        settings.preset = "custom"
        saveSettings()
        syncControlsFromSettings()
    }

    @objc private func onSliderOrSlodChanged() {
        guard !isApplyingUI else { return }
        updateScaleLabel()
        settings.preset = "custom"
        readControlsToSettings()
        syncControlsFromSettings()
    }

    @objc private func onSettingChanged() {
        guard !isApplyingUI else { return }
        updateScaleLabel()
        budgetValue.stringValue = "\(Int((budgetSlider.doubleValue / 512.0).rounded() * 512.0)) MB"
        readControlsToSettings()
        cbUpscaler.isEnabled = (settings.backend == "metal")
    }

    @objc private func onResetDefaults() {
        let exe = settings.gameExePath
        settings = LauncherSettings.defaults(exe: exe)
        saveSettings()
        syncControlsFromSettings()
        footerStatus.stringValue = "Reset to Apple M4 16 GB defaults."
    }

    @objc private func onRefreshStats() {
        refreshCacheStats()
    }

    @objc private func onOpenCache() {
        let cache = resolveCacheDir(repo: repoRoot)
        NSWorkspace.shared.open(cache)
    }

    @objc private func onClearStamp() {
        let stamp = resolveCacheDir(repo: repoRoot).appendingPathComponent("preload-state.txt")
        try? FileManager.default.removeItem(at: stamp)
        refreshCacheStats()
        footerStatus.stringValue = "Preload stamp cleared."
    }

    @objc private func onClearBook() {
        let pipes = resolveCacheDir(repo: repoRoot).appendingPathComponent("pipelines")
        for f in ["known-pipelines.bin", "known-shaders.bin"] {
            try? FileManager.default.removeItem(at: pipes.appendingPathComponent(f))
        }
        refreshCacheStats()
        footerStatus.stringValue = "Cleared known pipeline book — boot stall resolved."
    }

    @objc private func onCopyLog() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(consoleView.string, forType: .string)
    }

    @objc private func onClearLog() {
        consoleView.string = ""
    }

    @objc private func onFastPreload() {
        startPreload(warm: false)
    }

    @objc private func onDeepWarm() {
        startPreload(warm: true)
    }

    @objc private func onPlayOrStop() {
        if activeProcess != nil {
            stopRunningProcess()
            return
        }
        startGame()
    }

    // MARK: - Subprocess Execution

    private func buildEnv() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["VICTORY_HOST"] = settings.backend
        let effectiveMetalFX = (settings.backend == "metal") && (settings.metalfx || settings.framegen)
        env["VICTORY_UPSCALER"] = effectiveMetalFX ? "7" : "6"
        env["VICTORY_GPU_BUDGET_MB"] = String(settings.gpuBudgetMB)
        env["VICTORY_EVICT_EVERY"] = "30"
        env["VICTORY_RAM_LOW"] = "0.10"
        env["VICTORY_RAM_FREE"] = "0.15"
        env["VICTORY_IDLE_RELEASE_S"] = "45"
        env["VICTORY_TABLE_MEMO"] = "1"
        env["VICTORY_STALE_LEFT"] = "0"
        env["VICTORY_SLOT_ONCE"] = "0"
        env["VICTORY_INPLACE_MARKED_WIDENED"] = (settings.backend == "metal" && settings.inplaceBuffers) ? "1" : "0"
        env["VICTORY_RENDER_SCALE"] = String(format: "%.2f", settings.renderScale)

        env["VICTORY_INPLACE_BUFFERS"] = settings.inplaceBuffers ? "1" : "0"
        env["VICTORY_HEAP_WORKER"] = settings.heapWorker ? "1" : "0"
        env["VICTORY_ASYNC_COMPUTE"] = settings.asyncCompute ? "1" : "0"
        env["VICTORY_D3D12_WRITABLE_ALIAS"] = settings.writableAlias ? "1" : "0"
        if settings.backend == "metal" {
            env["VICTORY_D3D12_ENCODER_ORDER"] = "d3d12"
            env["VICTORY_D3D12_COPY_ENCODERS"] = "merge"
            env["VICTORY_D3D12_COMMIT_EVERY"] = "512"
            env["VICTORY_D3D12_COMMIT_FIRST"] = "64"
            env["VICTORY_D3D12_BUFFER_POOL"] = "1"
            env["VICTORY_D3D12_BUFFER_POOL_MB"] = "128"
            env["VICTORY_D3D12_GPU_KEEP"] = "250"
            env["VICTORY_D3D12_ASYNC_PRESENT"] = settings.asyncPresent ? "1" : "0"
            if settings.uavSizeFix {
                env["VICTORY_UAV_SIZE_LEVEL0"] = "07f451a14b13fecb"
            }
        }
        if settings.fpsLimit != "30" {
            env["VICTORY_FRAME_HZ"] = settings.fpsLimit
        } else {
            env.removeValue(forKey: "VICTORY_FRAME_HZ")
        }
        env["VICTORY_HUD"] = settings.showHud ? "1" : "0"
        env["VICTORY_SKIP_BINK"] = settings.skipBink ? "1" : "0"
        env["VICTORY_CORES"] = settings.pinCores ? "auto" : "0"
        env["VICTORY_PIPELINE_POOL"] = "auto"
        env["VICTORY_PIPELINE_AHEAD"] = "1"
        env["VICTORY_WRITTEN_CACHE"] = "1"
        env["VICTORY_GPU_HEAPS"] = settings.gpuHeaps ? "1" : "0"
        env["VICTORY_FLIGHT1"] = settings.flight1 ? "1" : "0"
        env["VICTORY_TEXTURE_BACK"] = settings.textureBack ? "1" : "0"
        if settings.preset == "turbo" {
            env["VICTORY_LEAVE_OUT"] = "MirrorReflection,InterpolateStrands,HairStrand,VisHair,TiledHairBlur,PuddleDetect,CascadeShadows_Ped,CableShadow"
            env["VICTORY_SKIP_RIVER_SLOD"] = "1"
            env["VICTORY_AMBIENT_SHADE"] = "0"
            env["VICTORY_LOD_SCALE"] = "0.35"
            env["VICTORY_SMALL_CULL"] = "2.5"
            env["VICTORY_VEHICLE_LOD_BIAS"] = "0.5"
            env["VICTORY_LOW_SHADOWS"] = "768"
            env["VICTORY_SHADOW_DIST"] = "min"
            env["VICTORY_LOW_VOLUMETRIC"] = "1"
            env["VICTORY_VOLUMETRIC_QUALITY"] = "1"
            env["VICTORY_TREE_QUALITY"] = "1"
            env["VICTORY_FOLIAGE_TIER"] = "0"
            env["VICTORY_TESS_LOW"] = "1"
            env["VICTORY_ITER_TIER"] = "0"
            env["VICTORY_WORLD_DIST_SCALE"] = "0.5"
            env["VICTORY_SHADOW_CASCADES"] = "2"
            env["VICTORY_GRASS_SHADOWS"] = "0"
            env["VICTORY_SHADOW_EXTRAS"] = "0"
            env["VICTORY_TREE_TESS"] = "0"
        } else {
            env["VICTORY_LEAVE_OUT"] = "MirrorReflection,InterpolateStrands,HairStrand,VisHair,TiledHairBlur,PuddleDetect,CascadeShadows_Ped,CableShadow"
            env["VICTORY_LOW_SHADOWS"] = "1024"
            env["VICTORY_SHADOW_CASCADES"] = "2"
            env["VICTORY_GRASS_SHADOWS"] = "0"
            env["VICTORY_SHADOW_EXTRAS"] = "0"
            env["VICTORY_TREE_TESS"] = "0"
        }
        env["VICTORY_PATCH_AMD"] = settings.rosettaCpuOpt ? "1" : "0"
        env["VICTORY_MWAITX_WAKE"] = settings.rosettaCpuOpt ? "1" : "0"
        env["VICTORY_APU_THREAD"] = settings.rosettaCpuOpt ? "1" : "0"
        env["VICTORY_HOST_QOS"] = settings.rosettaCpuOpt ? "1" : "0"
        env["VICTORY_METALFX"] = effectiveMetalFX ? "1" : "0"
        let effectiveFrameGen = (settings.backend == "metal") && settings.framegen
        env["VICTORY_FRAMEGEN"] = effectiveFrameGen ? "1" : "0"
        if effectiveFrameGen {
            let fxDir = repoRoot.appendingPathComponent("target/victoryfx")
            let fxDll = fxDir.appendingPathComponent("x86_64-windows/victoryfx.dll")
            if FileManager.default.fileExists(atPath: fxDll.path) {
                let prev = env["WINEDLLPATH"] ?? ""
                env["WINEDLLPATH"] = prev.isEmpty ? fxDir.path : "\(fxDir.path):\(prev)"
            }
        }
        if !settings.pipelineArchive {
            env["VICTORY_D3D12_PIPELINE_ARCHIVE"] = "0"
        }

        env["VICTORY_SKIP_PROP_SLOD"] = settings.skipPropSLOD ? "1" : "0"
        env["VICTORY_SKIP_GRASS_IMPOSTERS"] = settings.skipGrassImposters ? "1" : "0"
        env["VICTORY_SKIP_DISTANT_LIGHTS"] = settings.skipDistantLights ? "1" : "0"
        env["VICTORY_SKIP_PED_SLOD"] = settings.skipPedSLOD ? "1" : "0"
        env["VICTORY_SKIP_WEAPON_SLOD"] = settings.skipWeaponSLOD ? "1" : "0"

        env["VICTORY_PIPELINE_BOOK"] = settings.recordPipelineBook ? "1" : "0"
        env["VICTORY_PRELOAD"] = settings.preloadBeforeLaunch ? "1" : "0"
        env["VICTORY_WARM_BATCH"] = "250"
        return env
    }

    private func setBusy(_ busy: Bool, kind: String) {
        activeKind = busy ? kind : ""
        btnFastPreload.isEnabled = !busy
        btnDeepWarm.isEnabled = !busy
        btnFooterPreload.isEnabled = !busy
        if busy {
            btnPlayStop.title = "Stop"
            btnPlayStop.gradientColors = [
                NSColor(calibratedRed: 0.88, green: 0.20, blue: 0.28, alpha: 1.0).cgColor,
                NSColor(calibratedRed: 0.72, green: 0.14, blue: 0.24, alpha: 1.0).cgColor,
            ]
        } else {
            btnPlayStop.title = "Play GTA VI"
            btnPlayStop.gradientColors = [
                NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.58, alpha: 1.0).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.58, blue: 0.22, alpha: 1.0).cgColor,
            ]
            footerBar.isIndeterminate = false
        }
    }

    private func startPreload(warm: Bool) {
        guard activeProcess == nil else { return }
        readControlsToSettings()

        var args = [repoRoot.appendingPathComponent("tools/macos/preload.sh").path, "--force", "--no-ui", "--host", settings.backend]
        if warm { args.append("--warm") }
        if !settings.gameExePath.isEmpty {
            args.append(contentsOf: ["--exe", settings.gameExePath])
        }

        appendLog("\n=== \(warm ? "Deep Metal Pipeline Warm" : "Fast Shader Preload") ===\n")
        footerStatus.stringValue = warm ? "Warming Metal pipelines..." : "Running fast shader preload..."
        footerBar.isIndeterminate = true
        footerBar.startAnimation(nil)
        launchShellProcess(args: args, kind: "preload")
    }

    private func startGame() {
        readControlsToSettings()
        if settings.gameExePath.isEmpty || !FileManager.default.fileExists(atPath: posixPath(fromMaybeWine: settings.gameExePath)) {
            footerStatus.stringValue = "Please select game_scarlett_master.exe first."
            onChooseGame()
            return
        }

        var args = [repoRoot.appendingPathComponent("play-m4.sh").path, "--exe", settings.gameExePath]
        args.append(settings.backend == "d3d12" ? "--d3dmetal" : "--metal")
        if settings.backend == "metal" {
            let effectiveMetalFX = settings.metalfx || settings.framegen
            args.append(effectiveMetalFX ? "--metalfx" : "--no-metalfx")
            args.append(settings.framegen ? "--framegen" : "--no-framegen")
        } else {
            args.append("--no-metalfx")
            args.append("--no-framegen")
        }
        if settings.preset == "turbo" {
            args.append("--turbo")
        }
        if !settings.preloadBeforeLaunch {
            args.append("--no-preload")
        } else if !settings.showSplashUI {
            args.append("--no-ui")
        }
        if settings.recordPipelineBook {
            args.append("--record-pipelines")
        }
        let extra = settings.extraArgs.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        args.append(contentsOf: extra)

        appendLog("\n=== Launching GTA VI (\(settings.backend), scale \(String(format: "%.2f", settings.renderScale))) ===\n")
        footerStatus.stringValue = "Launching GTA VI..."
        footerBar.isIndeterminate = true
        footerBar.startAnimation(nil)
        launchShellProcess(args: args, kind: "play")
    }

    private func launchShellProcess(args: [String], kind: String) {
        try? runLogHandle?.close()
        runLogHandle = nil
        runLogBytes = 0
        let logURL = repoRoot.appendingPathComponent("target/macos/last-run.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        runLogHandle = try? FileHandle(forWritingTo: logURL)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = args
        proc.currentDirectoryURL = repoRoot
        proc.environment = buildEnv()

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            if let text = String(data: data, encoding: .utf8) {
                let normalized = text.replacingOccurrences(of: "\r", with: "\n")
                DispatchQueue.main.async {
                    self?.handleProcessOutput(normalized)
                }
            }
        }

        proc.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async {
                pipe.fileHandleForReading.readabilityHandler = nil
                guard let self = self else { return }
                try? self.runLogHandle?.close()
                self.runLogHandle = nil
                self.activeProcess = nil
                self.setBusy(false, kind: "")
                self.footerBar.stopAnimation(nil)
                self.footerBar.doubleValue = finished.terminationStatus == 0 ? 1.0 : 0.0
                self.footerStatus.stringValue = finished.terminationStatus == 0 ? "Finished cleanly" : "Exited with status \(finished.terminationStatus)"
                self.refreshCacheStats()
                if kind == "play" {
                    let repo = self.repoRoot
                    DispatchQueue.global(qos: .utility).async {
                        Self.killWineserver(repoRoot: repo)
                    }
                }
            }
        }

        do {
            try proc.run()
            activeProcess = proc
            setBusy(true, kind: kind)
        } catch {
            try? runLogHandle?.close()
            runLogHandle = nil
            appendLog("Failed to launch: \(error.localizedDescription)\n")
            footerStatus.stringValue = "Launch error: \(error.localizedDescription)"
            setBusy(false, kind: "")
        }
    }

    private func handleProcessOutput(_ chunk: String) {
        appendLog(chunk)
        for rawLine in chunk.split(separator: "\n") {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let range = line.range(of: #"(\d+)%"#, options: .regularExpression),
               let pct = Int(line[range].dropLast())
            {
                footerBar.isIndeterminate = false
                footerBar.doubleValue = Double(min(max(pct, 0), 100)) / 100.0
                footerStatus.stringValue = String(line.prefix(96))
            } else if line.contains("launching") || line.contains("Shaders & caches ready") || line.contains("Shader preload:") {
                footerStatus.stringValue = String(line.prefix(96))
            }
        }
    }

    nonisolated private static func findWineserver(repoRoot: URL) -> String? {
        let local = repoRoot.appendingPathComponent("target/wine-cx/bin/wineserver").path
        if FileManager.default.isExecutableFile(atPath: local) {
            return local
        }
        let cached = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/victory-macos/target/wine-cx/bin/wineserver").path
        if FileManager.default.isExecutableFile(atPath: cached) {
            return cached
        }
        return nil
    }

    nonisolated private static func killWineserver(repoRoot: URL) {
        guard let ws = findWineserver(repoRoot: repoRoot) else { return }
        for rel in ["target/wineprefix-play", "target/wineprefix"] {
            let prefix = repoRoot.appendingPathComponent(rel).path
            guard FileManager.default.fileExists(atPath: prefix) else { continue }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: ws)
            p.arguments = ["-k"]
            var env = ProcessInfo.processInfo.environment
            env["WINEPREFIX"] = prefix
            p.environment = env
            try? p.run()
            p.waitUntilExit()
        }
    }

    private func stopRunningProcess() {
        if let proc = activeProcess, proc.isRunning {
            let pid = proc.processIdentifier
            kill(-pid, SIGTERM)
            proc.terminate()
        }
        try? runLogHandle?.close()
        runLogHandle = nil
        Self.killWineserver(repoRoot: repoRoot)
        activeProcess = nil
        setBusy(false, kind: "")
        footerBar.stopAnimation(nil)
        footerBar.doubleValue = 0
        footerStatus.stringValue = "Stopped"
    }
}

// MARK: - Entry Point

let cliArgs = CommandLine.arguments
let isSmokeTest = cliArgs.contains("--smoke-test")
var rootOverride: String?
if let idx = cliArgs.firstIndex(of: "--root"), idx + 1 < cliArgs.count {
    rootOverride = cliArgs[idx + 1]
}
let rootURL = resolveRepoRoot(overridePath: rootOverride)

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let controller = LauncherController(repoRoot: rootURL, smokeTest: isSmokeTest)
    app.delegate = controller
    app.run()
}
