import AppKit
import ApplicationServices
import OSLog
import SwiftUI

/// Accepts the first click without the panel having to become active.
private final class FirstMouseHostingView: NSHostingView<BatteryMenuView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class MenuPanel: NSPanel {
    var onClick: () -> Void = {}

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown { onClick() }
        super.sendEvent(event)
    }
}

/// No icon of its own: covers the system Battery menu, while it is open, with the
/// same menu plus the charge limit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let menu = MenuState()
    private let plugIcon = PlugIcon()
    private let log = Logger(subsystem: "local.chargelimit", category: "panel")
    private var monitors: [Any?] = []
    private var tracking: Task<Void, Never>?
    /// Set once ours is clicked: that closes the system menu, so from then on only a click outside closes ours.
    private var isPinned = false
    private var isDismissed = false
    private lazy var panel = makePanel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { log.notice("Waiting for Accessibility access") }
        if Bundle.main.bundleIdentifier != nil { model.enableLaunchAtLoginOnce() }
        menu.onFinished = { [weak self] in self?.isDismissed = true }
        plugIcon.start()
        monitors = [
            // Global monitors only see clicks in other apps, so these are always outside our panel.
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { if self?.isPinned == true { self?.isDismissed = true } }
            },
            NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuBarClicked() }
            },
        ]
    }

    private func menuBarClicked() {
        let mouse = NSEvent.mouseLocation
        guard tracking == nil,
              let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(mouse) }),
              mouse.y > screen.frame.maxY - max(NSStatusBar.system.thickness, screen.safeAreaInsets.top) - 4
        else { return }
        tracking = Task {
            await track()
            panel.orderOut(nil)
            tracking = nil
        }
    }

    private func track() async {
        isPinned = false
        isDismissed = false
        var found: MenuSnapshot?
        for _ in 0..<40 where found == nil {
            try? await Task.sleep(for: .milliseconds(20))
            found = BatteryMenu.read()
        }
        guard let first = found else { return }
        var top = first.frame
        var wasBusy = false
        show(first)
        panel.orderFrontRegardless()
        log.info("Panel shown")
        Task { await model.refresh() }
        while !isDismissed {
            try? await Task.sleep(for: .milliseconds(150))
            if !isPinned {
                guard let snapshot = BatteryMenu.read() else {
                    if isPinned { continue }
                    return
                }
                top = snapshot.frame
                show(snapshot)
            } else {
                if wasBusy, !model.isBusy {
                    // The limit changed: reopen the system menu so its power source text is current.
                    try? await Task.sleep(for: .milliseconds(1200))
                    if !isDismissed { await BatteryMenu.reopen() }
                }
                if !menu.isPressing, let snapshot = BatteryMenu.read() { menu.rows = snapshot.rows }
                place(over: top)
            }
            wasBusy = model.isBusy
        }
    }

    private func show(_ snapshot: MenuSnapshot) {
        if menu.rows != snapshot.rows { menu.rows = snapshot.rows }
        place(over: snapshot.frame)
    }

    private func place(over system: CGRect) {
        guard let content = panel.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let height = max(content.fittingSize.height, system.height)
        let frame = CGRect(x: system.minX, y: system.maxY - height, width: system.width, height: height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private func makePanel() -> MenuPanel {
        let panel = MenuPanel(contentRect: CGRect(x: 0, y: 0, width: 308, height: 400),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = FirstMouseHostingView(rootView: BatteryMenuView(model: model, menu: menu))
        view.sizingOptions = [.intrinsicContentSize]
        panel.contentView = view
        panel.onClick = { [weak self] in self?.isPinned = true }
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        return panel
    }
}
