import AppKit
import ApplicationServices

struct MenuRow: Equatable, Identifiable {
    enum Kind: Equatable { case header, text, heading, button, mode(isOn: Bool) }
    let id: String
    let kind: Kind
    let label: String
    /// First row of a group; the system menu draws a separator above it.
    let startsGroup: Bool
}

struct MenuSnapshot: Equatable {
    let frame: CGRect
    let rows: [MenuRow]
}

/// Reads and drives the system Battery menu through Accessibility.
@MainActor
enum BatteryMenu {
    private static let padding: CGFloat = 14

    /// Contents of the open menu, frame in AppKit coordinates; nil when it is closed.
    static func read() -> MenuSnapshot? {
        guard let primary = NSScreen.screens.first, let elements = openRows() else { return nil }
        var rows: [MenuRow] = []
        var content = CGRect.null
        var lastBottom: CGFloat?
        for element in elements {
            guard let rect = frame(element), let row = row(element, index: rows.count, gap: rect.minY - (lastBottom ?? rect.minY))
            else { continue }
            rows.append(row)
            content = content.union(rect)
            lastBottom = max(lastBottom ?? rect.maxY, rect.maxY)
        }
        guard !content.isNull else { return nil }
        let box = content.insetBy(dx: -padding, dy: -padding)
        return MenuSnapshot(
            frame: CGRect(x: box.minX, y: primary.frame.maxY - box.maxY, width: box.width, height: box.height), rows: rows)
    }

    /// Presses a row of the system menu, reopening the menu first if it has closed.
    static func press(_ id: String) async -> Bool {
        try? await Task.sleep(for: .milliseconds(300)) // a click outside closes the menu; let that finish
        await reopen()
        guard let target = openRows()?.first(where: { identity($0) == id }) else { return false }
        return AXUIElementPerformAction(target, kAXPressAction as CFString) == .success
    }

    /// Opens the system menu, behind ours, unless it is open already.
    static func reopen() async {
        guard openRows() == nil, let icon = icons().first else { return }
        AXUIElementPerformAction(icon, kAXPressAction as CFString)
        for _ in 0..<40 where openRows() == nil { try? await Task.sleep(for: .milliseconds(25)) }
        try? await Task.sleep(for: .milliseconds(150))
    }

    /// Frames of the Battery icon in AppKit coordinates, one per menu bar.
    static func iconFrames() -> [CGRect] {
        guard let primary = NSScreen.screens.first else { return [] }
        return icons().compactMap(frame)
            .map { CGRect(x: $0.minX, y: primary.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
    }

    private static func application(_ bundleID: String) -> AXUIElement? {
        guard let owner = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return nil }
        let app = AXUIElementCreateApplication(owner.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)
        return app
    }

    private static func openRows() -> [AXUIElement]? {
        guard let app = application("com.apple.controlcenter") else { return nil }
        for window in elements(app, kAXWindowsAttribute) {
            for group in elements(window, kAXChildrenAttribute) {
                let rows = elements(group, kAXChildrenAttribute)
                if rows.contains(where: { string($0, kAXIdentifierAttribute) == "battery-header" }) { return rows }
            }
        }
        return nil
    }

    private static func icons() -> [AXUIElement] {
        guard let app = application("com.apple.MenuBarAgent") else { return [] }
        return elements(app, kAXWindowsAttribute).compactMap { findIcon(in: $0, depth: 3) }
    }

    private static func findIcon(in element: AXUIElement, depth: Int) -> AXUIElement? {
        if string(element, kAXIdentifierAttribute) == "com.apple.menuextra.battery" { return element }
        guard depth > 0 else { return nil }
        return elements(element, kAXChildrenAttribute).lazy.compactMap { findIcon(in: $0, depth: depth - 1) }.first
    }

    private static func row(_ element: AXUIElement, index: Int, gap: CGFloat) -> MenuRow? {
        let kind: MenuRow.Kind
        switch string(element, kAXRoleAttribute) {
        case kAXStaticTextRole:
            kind = string(element, kAXIdentifierAttribute) == "battery-header" ? .header : .text
        case "AXHeading": kind = .heading
        case kAXButtonRole: kind = .button
        case kAXCheckBoxRole: kind = .mode(isOn: (value(element, kAXValueAttribute) as? Int) == 1)
        default: return nil
        }
        let label = self.label(element)
        guard !label.isEmpty else { return nil }
        let isText = kind == .header || kind == .text
        return MenuRow(id: isText ? "text-\(index)" : identity(element), kind: kind, label: label,
                       startsGroup: kind != .header && gap > 10)
    }

    private static func label(_ element: AXUIElement) -> String {
        for name in [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute] {
            if let text = string(element, name), !text.isEmpty { return text }
        }
        return ""
    }

    private static func identity(_ element: AXUIElement) -> String {
        if let id = string(element, kAXIdentifierAttribute), !id.isEmpty { return id }
        return "\(string(element, kAXRoleAttribute) ?? "")-\(label(element))"
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? { value(element, name) as? String }

    private static func elements(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
        value(element, name) as? [AXUIElement] ?? []
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        guard let position = value(element, kAXPositionAttribute), let size = value(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &rect.size) else { return nil }
        return rect
    }
}
