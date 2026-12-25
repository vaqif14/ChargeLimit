import AppKit
import ChargeLimitCore
import Observation
import OSLog
import ServiceManagement

@MainActor
@Observable
final class AppModel {
    private(set) var isAdapterCut = false
    private(set) var status: LimitStatus?
    private var limits: [Int] = []
    var stops: [Int] { LimitStops.visible(available: limits, current: status?.limit) }
    private(set) var errorText: String?
    private(set) var isBusy = false
    private(set) var competingApp: String?
    /// Installed by scripts/install-app.sh: launchd starts it, and a login item would start a second copy.
    let isSystemInstall = Bundle.main.bundlePath.hasPrefix("/Library/")
    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored private var limiter: ChargeLimiter?
    @ObservationIgnored private let log = Logger(subsystem: "local.chargelimit", category: "app")
    private static let competitors = ["com.apphousekitchen.aldente-pro", "com.apphousekitchen.aldente"]

    init() {
        do {
            limiter = ChargeLimiter(backend: try SystemChargeBackend())
        } catch {
            report(error)
        }
        Task {
            // System Settings can change the limit too, so keep the menu in step with it.
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func apply(_ limit: Int) {
        run { try await $0.apply(limit) }
    }

    /// There is no icon to start it from, so login start is on unless the user turns it off.
    func enableLaunchAtLoginOnce() {
        guard !isSystemInstall, !UserDefaults.standard.bool(forKey: "didOfferLogin") else { return }
        UserDefaults.standard.set(true, forKey: "didOfferLogin")
        if !launchesAtLogin { toggleLaunchAtLogin() }
    }

    func toggleLaunchAtLogin() {
        do {
            if launchesAtLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            report(error)
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func run(_ action: @escaping @Sendable (ChargeLimiter) async throws -> LimitStatus) {
        guard let limiter, !isBusy else { return }
        isBusy = true
        errorText = nil
        Task {
            do {
                let applied = try await action(limiter)
                log.info("Limit now \(applied.limit), mode \(String(describing: applied.mode), privacy: .public)")
            } catch {
                report(error)
            }
            isBusy = false
            await refresh()
        }
    }

    func refresh() async {
        isAdapterCut = LowLimit.isAdapterCut
        competingApp = NSWorkspace.shared.runningApplications
            .first { Self.competitors.contains($0.bundleIdentifier ?? "") }?.localizedName
        guard let limiter else { return }
        do {
            limits = try await limiter.availableLimits() // grows once the helper is installed
            status = try await limiter.status()
        } catch {
            report(error)
        }
    }

    private func report(_ error: any Error) {
        log.error("\(error.localizedDescription, privacy: .public)")
        errorText = error.localizedDescription
    }
}
