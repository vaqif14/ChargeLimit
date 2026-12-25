import AppKit
import ChargeLimitCore
import SwiftUI

/// The system Battery menu redrawn with the charge limit under Energy Mode.
/// Every other row is a copy of a system row and presses the original.
struct BatteryMenuView: View {
    let model: AppModel
    let menu: MenuState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(Array(items.enumerated()), id: \.element.id) { index, row in
                if row.startsGroup { separator }
                rowView(row)
                if index == limitIndex {
                    separator
                    limitSection
                }
            }
            if limitIndex == nil {
                separator
                limitSection
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .menuBackground), in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5) }
        .environment(\.controlActiveState, .key)
        .contextMenu {
            Toggle("Open ChargeLimit at Login", isOn: Binding(
                get: { model.launchesAtLogin },
                set: { _ in model.toggleLaunchAtLogin() }
            ))
            Button("Quit ChargeLimit") { NSApplication.shared.terminate(nil) }
        }
    }

    private var items: [MenuRow] { menu.rows.filter { $0.kind != .header } }

    /// Position of the last energy mode.
    private var limitIndex: Int? {
        items.lastIndex { if case .mode = $0.kind { true } else { false } }
    }

    private var separator: some View { Divider().padding(.vertical, 6) }

    private var header: some View {
        let texts = menu.rows.filter { $0.kind == .header }.map(\.label)
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(texts.first ?? "").font(.system(size: 13, weight: .bold))
                Spacer()
                Text(texts.dropFirst().first ?? "").foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(.bottom, 4)
            ForEach(Array(texts.dropFirst(2).enumerated()), id: \.offset) { _, text in
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func rowView(_ row: MenuRow) -> some View {
        switch row.kind {
        case .header: EmptyView()
        case .text: Text(row.label).font(.system(size: 12)).foregroundStyle(.secondary).frame(height: 22)
        case .heading: sectionTitle(row.label).padding(.bottom, 3)
        case .button:
            MenuButton { menu.press(row) } label: {
                if let icon = appIcon(row.label) { Image(nsImage: icon).resizable().frame(width: 18, height: 18) }
                Text(row.label)
            }
            .frame(height: 22)
        case let .mode(isOn):
            MenuButton { menu.press(row) } label: {
                Image(systemName: modeSymbol(row.id))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isOn ? Color.white : .secondary)
                    .frame(width: 26, height: 26)
                    .background(isOn ? Color.accentColor : Color.primary.opacity(0.12), in: .circle)
                Text(row.label)
            }
            .frame(height: 32)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }

    private var limitSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle("Charge Limit")
                Spacer()
                if model.isAdapterCut { Text("On battery to hold the limit").font(.caption).foregroundStyle(.secondary) }
            }
            LimitSlider(stops: model.stops, selected: model.status?.limit,
                        isPaused: model.status?.mode == .paused, isBusy: model.isBusy) { model.apply($0) }
                .disabled(model.isBusy)
            if let app = model.competingApp { warning("\(app) işləyir və limiti dəyişə bilər") }
            if let error = model.errorText { warning(error) }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
    }

    private func modeSymbol(_ id: String) -> String {
        switch id {
        case "energy-mode-low": "battery.25percent"
        case "energy-mode-high": "forward.fill"
        default: "battery.100percent"
        }
    }

    private func appIcon(_ label: String) -> NSImage? {
        NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.lastPathComponent == label || $0.localizedName == label
        }?.icon
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption).foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MenuButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { label; Spacer(minLength: 0) }
                .padding(.horizontal, 6)
                .frame(maxHeight: .infinity)
                .background(hovering ? Color.primary.opacity(0.1) : .clear, in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
        .onHover { hovering = $0 }
    }
}

private extension NSColor {
    /// Opaque, because the system menu is open right behind this one.
    static let menuBackground = NSColor(name: nil) {
        $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.18, alpha: 1) : NSColor(white: 0.96, alpha: 1)
    }
}

/// Evenly spaced stops; the limit is applied once, when the drag ends.
private struct LimitSlider: View {
    let stops: [Int]
    let selected: Int?
    let isPaused: Bool
    let isBusy: Bool
    let onCommit: (Int) -> Void
    @State private var position = 0.0
    @State private var isDragging = false

    var body: some View {
        if stops.count > 1 {
            VStack(spacing: 2) {
                Slider(value: $position, in: 0...Double(stops.count - 1), step: 1) {
                    Text("Şarj limiti")
                } onEditingChanged: { editing in
                    isDragging = editing
                    if !editing { commit() }
                }
                .labelsHidden()
                .accessibilityValue("\(stops[index])%")
                HStack(spacing: 0) {
                    ForEach(Array(stops.enumerated()), id: \.element) { offset, stop in
                        if offset > 0 { Spacer(minLength: 0) }
                        Text("\(stop)%")
                            .font(.caption.weight(offset == index ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(offset == index && !isPaused ? Color.accentColor : .secondary)
                            .frame(width: 36, alignment: offset == 0 ? .leading : offset == stops.count - 1 ? .trailing : .center)
                    }
                }
            }
            .onAppear(perform: sync)
            .onChange(of: selected) { sync() }
            .onChange(of: stops) { sync() }
            .onChange(of: isBusy) { if !isBusy { sync() } } // snaps back if the limit was refused
        }
    }

    private var index: Int { min(max(Int(position.rounded()), 0), stops.count - 1) }

    private func commit() {
        if stops[index] != selected || isPaused { onCommit(stops[index]) }
    }

    private func sync() {
        guard !isDragging, let selected, let match = stops.firstIndex(of: selected) else { return }
        position = Double(match)
    }
}
