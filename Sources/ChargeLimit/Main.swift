import AppKit
import ChargeLimitCore
import Foundation

@main
enum Main {
    // Not async: NSApplication.run() inside an async main would block every main-actor task.
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if let command = args.first, ["--status", "--set", "--pause"].contains(command) {
            Task { exit(await runCommand(command, value: args.dropFirst().first)) }
            dispatchMain()
        }
        runApp()
    }

    @MainActor private static func runApp() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func runCommand(_ command: String, value: String?) async -> Int32 {
        do {
            let limiter = ChargeLimiter(backend: try SystemChargeBackend())
            switch command {
            case "--set":
                guard let value, let limit = Int(value) else {
                    FileHandle.standardError.write(Data("İstifadə: --set <faiz>\n".utf8))
                    return 2
                }
                try await limiter.apply(limit)
            case "--pause":
                try await limiter.pause()
            default:
                break
            }
            let status = try await limiter.status()
            print("limit \(status.limit)% · \(status.mode)")
            if let battery = BatteryReading.current() { print(battery.summary(limit: status)) }
            return 0
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}
