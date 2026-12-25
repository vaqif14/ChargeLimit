import AppKit
import SwiftUI

/// The icon of an energy mode, with the symbols, size and shades of the system Battery menu.
struct ModeIcon: View {
    let id: String
    let isOn: Bool
    @Environment(\.colorScheme) private var scheme

    private static let size: CGFloat = 13.5

    var body: some View {
        image
            .frame(width: 26, height: 26)
            .background(isOn ? Color.accentColor : Color.primary.opacity(0.12), in: .circle)
    }

    @ViewBuilder private var image: some View {
        if id == "energy-mode-high", let symbol = Self.highPower(ink) {
            Image(nsImage: symbol)
        } else {
            Image(systemName: publicSymbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: Self.size, weight: .medium))
                .foregroundStyle(Color(nsColor: ink))
        }
    }

    private var ink: NSColor {
        if isOn { return .white }
        return scheme == .dark ? NSColor(white: 1, alpha: 0.42) : NSColor(white: 0, alpha: 0.42)
    }

    private var publicSymbol: String {
        switch id {
        case "energy-mode-low": "battery.25percent"
        case "energy-mode-high": "forward.fill"
        default: "battery.100percent"
        }
    }

    /// Not a public symbol. If a macOS update removes it, the public one above is used.
    private static func highPower(_ ink: NSColor) -> NSImage? {
        let load = NSSelectorFromString("imageWithPrivateSystemSymbolName:accessibilityDescription:")
        guard NSImage.responds(to: load),
              let symbol = NSImage.perform(load, with: "arrowtriangle.right.3.battery.0percent", with: nil)?
                  .takeUnretainedValue() as? NSImage else { return nil }
        return symbol.withSymbolConfiguration(
            .init(pointSize: size, weight: .medium).applying(.init(hierarchicalColor: ink)))
    }
}
