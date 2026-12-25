import AppKit
import ChargeLimitCore

/// macOS shows the bolt whenever the adapter is connected, even when nothing is
/// charging. This covers the system icon with a battery and plug in that case.
/// Clicks pass through to the system icon.
@MainActor
final class PlugIcon {
    private var windows: [NSWindow] = []
    private var timer: Timer?

    func start() {
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        update()
    }

    private func update() {
        var frames: [CGRect] = []
        let battery = BatteryReading.current()
        if let battery, battery.onAC, !battery.isCharging { frames = BatteryMenu.iconFrames() }
        while windows.count < frames.count { windows.append(makeWindow()) }
        for (index, window) in windows.enumerated() {
            guard index < frames.count else {
                window.orderOut(nil)
                continue
            }
            if window.frame != frames[index] { window.setFrame(frames[index], display: true) }
            (window.contentView as? PlugBatteryView)?.percent = battery?.percent ?? 0
            if !window.isVisible { window.orderFrontRegardless() }
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = PlugBatteryView()
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        return window
    }
}

private final class PlugBatteryView: NSView {
    var percent = 0 { didSet { if percent != oldValue { needsDisplay = true } } }

    override func viewDidChangeEffectiveAppearance() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let ink = dark ? NSColor.white : .black
        let paper = dark ? NSColor.black : .white
        // One point taller than the system battery on each side, which hides the tips of its bolt.
        let body = NSRect(x: 0.5, y: bounds.midY - 7.5, width: 23, height: 15)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: body, xRadius: 4.5, yRadius: 4.5).addClip()
        (dark ? NSColor(white: 0.5, alpha: 1) : NSColor(white: 0.6, alpha: 1)).setFill()
        body.fill()
        ink.setFill()
        NSRect(x: body.minX, y: body.minY, width: body.width * CGFloat(percent) / 100, height: body.height).fill()
        NSGraphicsContext.restoreGraphicsState()

        let style = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
            .applying(.init(paletteColors: [paper]))
        guard let plug = NSImage(systemSymbolName: "powerplug.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(style) else { return }
        plug.draw(in: NSRect(x: body.midX - plug.size.width / 2, y: body.midY - plug.size.height / 2,
                             width: plug.size.width, height: plug.size.height))
    }
}
