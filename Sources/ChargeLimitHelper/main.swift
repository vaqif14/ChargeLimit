import ChargeLimitCore
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import OSLog

// Root daemon. Input: the target file. Output: the adapter switch (CHIE), nothing else.

let store = FileLowLimitStore()
let log = Logger(subsystem: "local.chargelimit", category: "helper")

@MainActor
final class Helper {
    private var sleeping = false
    private var powerPort: io_connect_t = 0
    private var sources: [any DispatchSourceProtocol] = []

    func evaluate() {
        let percent = BatteryReading.current()?.percent
        let isCut = LowLimit.isAdapterCut
        let cut = !sleeping && LowLimit.shouldCut(
            target: store.read(), percent: percent, lidClosed: BatteryReading.isLidClosed, isCut: isCut)
        guard cut != isCut else { return }
        if LowLimit.setAdapterCut(cut) {
            log.notice("Adapter \(cut ? "cut" : "connected", privacy: .public) at \(percent ?? -1)%")
        } else {
            log.error("Could not \(cut ? "cut" : "connect", privacy: .public) the adapter")
        }
    }

    func run() {
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { exit(LowLimit.setAdapterCut(false) ? 0 : 1) }
            source.resume()
            sources.append(source)
        }
        let fd = open(FileLowLimitStore.systemPath, O_EVTONLY | O_NOFOLLOW | O_CLOEXEC)
        if fd >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { self.evaluate() } }
            source.resume()
            sources.append(source)
        }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 15, leeway: .seconds(2))
        timer.setEventHandler { MainActor.assumeIsolated { self.evaluate() } }
        timer.resume()
        sources.append(timer)
        observeSleep()
        CFRunLoopRun()
    }

    /// Nothing can watch the battery during sleep, so the adapter is always
    /// reconnected first; macOS's own 80% limit still applies.
    private func observeSleep() {
        var port: IONotificationPortRef?
        var notifier: io_object_t = 0
        let context = Unmanaged.passUnretained(self).toOpaque()
        powerPort = IORegisterForSystemPower(context, &port, { context, _, message, argument in
            guard let context else { return }
            let helper = Unmanaged<Helper>.fromOpaque(context).takeUnretainedValue()
            let id = Int(bitPattern: argument)
            MainActor.assumeIsolated { helper.handlePower(message, id) }
        }, &notifier)
        guard powerPort != 0, let port else {
            log.error("Sleep notifications unavailable")
            exit(LowLimit.setAdapterCut(false) ? 1 : 2)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)
    }

    private func handlePower(_ message: UInt32, _ id: Int) {
        switch message {
        case 0xE000_0270: // kIOMessageCanSystemSleep
            IOAllowPowerChange(powerPort, id)
        case 0xE000_0280: // kIOMessageSystemWillSleep
            sleeping = true
            evaluate()
            IOAllowPowerChange(powerPort, id)
        case 0xE000_0300: // kIOMessageSystemHasPoweredOn
            sleeping = false
            evaluate()
        default:
            break
        }
    }
}

switch CommandLine.arguments.dropFirst().first {
case "--check": // read-only
    let percent = BatteryReading.current()?.percent
    let cut = LowLimit.isAdapterCut
    print("supported \(LowLimit.isSupported) target \(store.read() ?? 0) percent \(percent ?? -1) cut \(cut) lidClosed \(BatteryReading.isLidClosed)")
    for target in LowLimit.allowed {
        print("target \(target): cut \(LowLimit.shouldCut(target: target, percent: percent, lidClosed: BatteryReading.isLidClosed, isCut: cut))")
    }
case "--connect":
    exit(LowLimit.setAdapterCut(false) ? 0 : 1)
case nil:
    guard getuid() == 0, LowLimit.isSupported else {
        log.error("Needs root and a Mac with adapter control")
        exit(1)
    }
    Helper().run()
default:
    exit(2)
}
