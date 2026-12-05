import AppKit
import Foundation
import QuartzCore

private struct Config: Sendable {
    var splashPath: String?
    var title: String = "VIctory · Shader Preload"
    var subtitle: String = "Warming shaders & Metal caches before launch"
    var skipFile: String?
}

private func parseArgs() -> Config? {
    var cfg = Config()
    let args = CommandLine.arguments
    var i = 1
    while i < args.count {
        switch args[i] {
        case "--splash":
            i += 1
            if i < args.count { cfg.splashPath = args[i] }
        case "--title":
            i += 1
            if i < args.count { cfg.title = args[i] }
        case "--subtitle":
            i += 1
            if i < args.count { cfg.subtitle = args[i] }
        case "--skip-file":
            i += 1
            if i < args.count { cfg.skipFile = args[i] }
        case "-h", "--help":
            print("""
            Usage: preload-window [--splash <path>] [--title <text>] [--subtitle <text>] [--skip-file <path>]

            Reads line-delimited commands from stdin (tab-separated preferred):
              STEP\\t<badge>\\t<title>
              PROGRESS\\t<0..1>\\t<right_label>\\t<detail>
              INDETERMINATE\\t<right_label>\\t<detail>
              STATUS\\t<detail>
              DONE\\t<detail>
              CLOSE
            """)
            return nil
        default:
            break
        }
        i += 1
    }
    return cfg
}

private enum Command: Sendable {
    case step(badge: String, title: String)
    case progress(fraction: Double, rightLabel: String, detail: String)
    case indeterminate(rightLabel: String, detail: String)
    case status(detail: String)
    case done(detail: String)
    case close
}

private func parseCommand(_ rawLine: String) -> Command? {
    let line = rawLine.trimmingCharacters(in: .newlines)
    if line.isEmpty { return nil }
    if line.contains("\t") {
        let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        switch parts[0] {
        case "STEP":
            let badge = parts.count > 1 ? parts[1] : ""
            let title = parts.count > 2 ? parts[2] : ""
            return .step(badge: badge, title: title)
        case "PROGRESS":
            let f = parts.count > 1 ? (Double(parts[1]) ?? 0.0) : 0.0
            let right = parts.count > 2 ? parts[2] : ""
            let detail = parts.count > 3 ? parts[3] : ""
            return .progress(fraction: min(max(f, 0.0), 1.0), rightLabel: right, detail: detail)
        case "INDETERMINATE":
            let right = parts.count > 1 ? parts[1] : ""
            let detail = parts.count > 2 ? parts[2] : ""
            return .indeterminate(rightLabel: right, detail: detail)
        case "STATUS":
            let detail = parts.count > 1 ? parts[1] : ""
            return .status(detail: detail)
        case "DONE":
            let detail = parts.count > 1 ? parts[1] : "Ready to launch"
            return .done(detail: detail)
        case "CLOSE":
            return .close
        default:
            return .status(detail: line)
        }
    } else {
        let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true).map(String.init)
        guard let op = parts.first else { return nil }
        switch op {
        case "STEP":
            if parts.count >= 4, let idx = Int(parts[1]), let total = Int(parts[2]) {
                return .step(badge: "STEP \(idx)/\(total)", title: parts[3])
            }
            return .step(badge: parts.count > 1 ? parts[1] : "", title: parts.count > 2 ? parts[2...].joined(separator: " ") : "")
        case "PROGRESS":
            let f = parts.count > 1 ? (Double(parts[1]) ?? 0.0) : 0.0
            let right = parts.count > 2 ? parts[2] : ""
            let detail = parts.count > 3 ? parts[3] : ""
            return .progress(fraction: min(max(f, 0.0), 1.0), rightLabel: right, detail: detail)
        case "INDETERMINATE":
            return .indeterminate(rightLabel: "", detail: parts.dropFirst().joined(separator: " "))
        case "STATUS":
            return .status(detail: parts.dropFirst().joined(separator: " "))
        case "DONE":
            return .done(detail: parts.count > 1 ? parts.dropFirst().joined(separator: " ") : "Ready")
        case "CLOSE":
            return .close
        default:
            return .status(detail: line)
        }
    }
}

@MainActor
private final class AspectFillImageView: NSView {
    private var image: NSImage?

    init(image: NSImage?) {
        self.image = image
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        if let img = image, img.size.width > 0, img.size.height > 0 {
            let boundsRatio = bounds.width / max(bounds.height, 1)
            let imgRatio = img.size.width / img.size.height
            var drawRect = bounds
            if imgRatio > boundsRatio {
                let w = bounds.height * imgRatio
                drawRect = NSRect(x: (bounds.width - w) * 0.5, y: 0, width: w, height: bounds.height)
            } else {
                let h = bounds.width / max(imgRatio, 0.001)
                drawRect = NSRect(x: 0, y: (bounds.height - h) * 0.5, width: bounds.width, height: h)
            }
            img.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else {
            let colors = [
                NSColor(calibratedRed: 0.14, green: 0.05, blue: 0.22, alpha: 1.0).cgColor,
                NSColor(calibratedRed: 0.07, green: 0.03, blue: 0.12, alpha: 1.0).cgColor,
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: bounds.height),
                    end: CGPoint(x: bounds.width, y: 0),
                    options: []
                )
            }
        }
    }
}

@MainActor
private final class ScrimView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let colors = [
            NSColor(calibratedRed: 0.07, green: 0.025, blue: 0.12, alpha: 0.96).cgColor,
            NSColor(calibratedRed: 0.07, green: 0.025, blue: 0.12, alpha: 0.72).cgColor,
            NSColor(calibratedRed: 0.07, green: 0.025, blue: 0.12, alpha: 0.18).cgColor,
            NSColor(calibratedRed: 0.07, green: 0.025, blue: 0.12, alpha: 0.0).cgColor,
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.28, 0.58, 1.0]
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locations) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: bounds.height),
                options: []
            )
        }
    }
}

@MainActor
private final class ViceProgressBar: NSView {
    private let trackLayer = CALayer()
    private let fillLayer = CAGradientLayer()
    private var currentFraction: Double = 0.0
    private var targetFraction: Double = 0.0
    private var indeterminate: Bool = true
    private var shimmerPhase: Double = 0.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        trackLayer.backgroundColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        trackLayer.cornerRadius = 4.5
        layer?.addSublayer(trackLayer)

        fillLayer.colors = [
            NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.58, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 1.0, green: 0.66, blue: 0.25, alpha: 1.0).cgColor,
        ]
        fillLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        fillLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        fillLayer.cornerRadius = 4.5
        fillLayer.shadowColor = NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.56, alpha: 0.85).cgColor
        fillLayer.shadowRadius = 8
        fillLayer.shadowOpacity = 0.65
        fillLayer.shadowOffset = .zero
        layer?.addSublayer(fillLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setProgress(_ fraction: Double) {
        indeterminate = false
        targetFraction = min(max(fraction, 0.0), 1.0)
    }

    func setIndeterminate(_ enabled: Bool) {
        indeterminate = enabled
    }

    func snapToFull() {
        indeterminate = false
        targetFraction = 1.0
        currentFraction = 1.0
        updateLayerFrames()
    }

    func tick(dt: Double) {
        if indeterminate {
            shimmerPhase = (shimmerPhase + dt * 0.85).truncatingRemainder(dividingBy: 1.4)
        } else {
            let diff = targetFraction - currentFraction
            if abs(diff) < 0.001 {
                currentFraction = targetFraction
            } else {
                currentFraction += diff * min(1.0, dt * 12.0)
            }
        }
        updateLayerFrames()
    }

    override func layout() {
        super.layout()
        updateLayerFrames()
    }

    private func updateLayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        if indeterminate {
            let pillW = bounds.width * 0.28
            let x = CGFloat(shimmerPhase - 0.3) * bounds.width
            let clippedX = max(0, x)
            let clippedRight = min(bounds.width, x + pillW)
            fillLayer.frame = NSRect(
                x: clippedX,
                y: 0,
                width: max(0, clippedRight - clippedX),
                height: bounds.height
            )
        } else {
            let w = currentFraction > 0.0 ? max(bounds.height, bounds.width * CGFloat(currentFraction)) : 0.0
            fillLayer.frame = NSRect(x: 0, y: 0, width: min(bounds.width, w), height: bounds.height)
        }
        CATransaction.commit()
    }
}

@MainActor
private final class PreloadWindow: NSWindow {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

@MainActor
private final class AppController: NSObject, NSApplicationDelegate {
    private let config: Config
    private var window: PreloadWindow!
    private var stepBadge: NSTextField!
    private var stepTitle: NSTextField!
    private var rightLabel: NSTextField!
    private var detailLabel: NSTextField!
    private var progressBar: ViceProgressBar!
    private var skipButton: NSButton!
    private var tickTimer: Timer?
    private var isClosing = false

    init(config: Config) {
        self.config = config
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildWindow()
        startTicker()
        startStdinReader()
    }

    private func buildWindow() {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxW = screenFrame.width * 0.80
        let maxH = screenFrame.height * 0.80
        let targetW = min(1024.0, maxW, maxH * (16.0 / 9.0))
        let targetH = targetW * (9.0 / 16.0)
        let origin = NSPoint(
            x: screenFrame.midX - targetW * 0.5,
            y: screenFrame.midY - targetH * 0.5
        )
        let rect = NSRect(origin: origin, size: NSSize(width: targetW, height: targetH))

        window = PreloadWindow(
            contentRect: rect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.onEscape = { [weak self] in self?.handleSkip() }

        let root = NSView(frame: NSRect(origin: .zero, size: rect.size))
        root.wantsLayer = true
        root.layer?.cornerRadius = 16
        root.layer?.masksToBounds = true
        root.layer?.borderWidth = 1.0
        root.layer?.borderColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        window.contentView = root

        let splashImage = config.splashPath.flatMap { NSImage(contentsOfFile: $0) }
        let bgView = AspectFillImageView(image: splashImage)
        bgView.frame = root.bounds
        bgView.autoresizingMask = [.width, .height]
        root.addSubview(bgView)

        let scrim = ScrimView(frame: root.bounds)
        scrim.autoresizingMask = [.width, .height]
        root.addSubview(scrim)

        let padX: CGFloat = 34
        let padBottom: CGFloat = 24

        // Bottom row: detail text on left, Skip (Esc) on right.
        skipButton = NSButton(title: "Skip (Esc)", target: self, action: #selector(onSkipPressed))
        skipButton.isBordered = false
        skipButton.wantsLayer = true
        skipButton.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        skipButton.layer?.borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
        skipButton.layer?.borderWidth = 1.0
        skipButton.layer?.cornerRadius = 13
        skipButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        skipButton.contentTintColor = NSColor(white: 0.96, alpha: 1.0)
        skipButton.frame = NSRect(x: rect.width - padX - 98, y: padBottom, width: 98, height: 26)
        root.addSubview(skipButton)

        detailLabel = NSTextField(labelWithString: config.subtitle)
        detailLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .regular)
        detailLabel.textColor = NSColor(white: 0.84, alpha: 0.92)
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.frame = NSRect(x: padX, y: padBottom + 4, width: rect.width - padX * 2 - 112, height: 18)
        root.addSubview(detailLabel)

        // Progress bar above detail row.
        progressBar = ViceProgressBar(frame: NSRect(x: padX, y: padBottom + 38, width: rect.width - padX * 2, height: 9))
        root.addSubview(progressBar)

        // Step badge, step title, and percentage/ETA above bar.
        stepBadge = NSTextField(labelWithString: "PRELOAD")
        stepBadge.alignment = .center
        stepBadge.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        stepBadge.textColor = NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.88, alpha: 1.0)
        stepBadge.wantsLayer = true
        stepBadge.layer?.backgroundColor = NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.58, alpha: 0.24).cgColor
        stepBadge.layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.58, alpha: 0.55).cgColor
        stepBadge.layer?.borderWidth = 1.0
        stepBadge.layer?.cornerRadius = 10
        stepBadge.frame = NSRect(x: padX, y: padBottom + 59, width: 84, height: 20)
        root.addSubview(stepBadge)

        rightLabel = NSTextField(labelWithString: "0%")
        rightLabel.alignment = .right
        rightLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
        rightLabel.textColor = NSColor(white: 0.96, alpha: 1.0)
        rightLabel.frame = NSRect(x: rect.width - padX - 180, y: padBottom + 59, width: 180, height: 20)
        root.addSubview(rightLabel)

        stepTitle = NSTextField(labelWithString: config.title)
        stepTitle.font = NSFont.systemFont(ofSize: 15.5, weight: .semibold)
        stepTitle.textColor = .white
        stepTitle.lineBreakMode = .byTruncatingTail
        stepTitle.frame = NSRect(x: padX + 96, y: padBottom + 58, width: rect.width - padX * 2 - 96 - 190, height: 22)
        root.addSubview(stepTitle)

        window.alphaValue = 0.0
        NSApp.setActivationPolicy(.accessory)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            window.animator().alphaValue = 1.0
        }
    }

    private func startTicker() {
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.progressBar.tick(dt: 1.0 / 60.0)
            }
        }
    }

    private func startStdinReader() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            while let line = readLine(strippingNewline: false) {
                if let cmd = parseCommand(line) {
                    DispatchQueue.main.async {
                        self?.apply(cmd)
                    }
                }
            }
            DispatchQueue.main.async {
                self?.fadeOutAndExit(code: 0)
            }
        }
    }

    private func apply(_ cmd: Command) {
        switch cmd {
        case .step(let badge, let title):
            if !badge.isEmpty { stepBadge.stringValue = badge }
            if !title.isEmpty { stepTitle.stringValue = title }
        case .progress(let fraction, let right, let detail):
            progressBar.setProgress(fraction)
            if !right.isEmpty { rightLabel.stringValue = right }
            if !detail.isEmpty { detailLabel.stringValue = detail }
        case .indeterminate(let right, let detail):
            progressBar.setIndeterminate(true)
            rightLabel.stringValue = right
            if !detail.isEmpty { detailLabel.stringValue = detail }
        case .status(let detail):
            if !detail.isEmpty { detailLabel.stringValue = detail }
        case .done(let detail):
            progressBar.snapToFull()
            rightLabel.stringValue = "100%"
            if !detail.isEmpty { detailLabel.stringValue = detail }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                self?.fadeOutAndExit(code: 0)
            }
        case .close:
            fadeOutAndExit(code: 0)
        }
    }

    @objc private func onSkipPressed() {
        handleSkip()
    }

    private func handleSkip() {
        if let skipPath = config.skipFile {
            FileManager.default.createFile(atPath: skipPath, contents: Data())
        }
        detailLabel.stringValue = "Skipping remaining preload — keeping completed cache..."
        fadeOutAndExit(code: 10)
    }

    private func fadeOutAndExit(code: Int32) {
        guard !isClosing else { return }
        isClosing = true
        tickTimer?.invalidate()
        tickTimer = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.20
            window.animator().alphaValue = 0.0
        }, completionHandler: {
            exit(code)
        })
    }
}

if let cfg = parseArgs() {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppController(config: cfg)
        app.delegate = delegate
        app.run()
    }
}
