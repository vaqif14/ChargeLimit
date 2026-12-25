import Observation
import OSLog

/// Last known rows of the system menu, kept while it is closed behind ours.
@MainActor
@Observable
final class MenuState {
    var rows: [MenuRow] = []
    @ObservationIgnored var onFinished: () -> Void = {}
    @ObservationIgnored private(set) var isPressing = false
    @ObservationIgnored private let log = Logger(subsystem: "local.chargelimit", category: "menu")

    func press(_ row: MenuRow) {
        guard !isPressing else { return }
        isPressing = true
        if case .mode = row.kind { select(row.id) } // shown at once, corrected by the next read
        Task {
            let pressed = await BatteryMenu.press(row.id)
            if !pressed { log.error("System menu row not found: \(row.id, privacy: .public)") }
            try? await Task.sleep(for: .milliseconds(350))
            if let snapshot = BatteryMenu.read() {
                rows = snapshot.rows
            } else if pressed {
                onFinished() // the row opened something and closed the system menu
            }
            isPressing = false
        }
    }

    private func select(_ id: String) {
        rows = rows.map {
            guard case .mode = $0.kind else { return $0 }
            return MenuRow(id: $0.id, kind: .mode(isOn: $0.id == id), label: $0.label, startsGroup: $0.startsGroup)
        }
    }
}
