import Foundation
import IOKit.ps
import Testing
@testable import ChargeLimitCore

private final class FakeBackend: ChargeBackend {
    struct Refused: Error {}
    enum Override { case none, clearable, permanent }

    var current = LimitStatus(limit: 100, mode: .off)
    let override: Override
    let refuses: Bool
    private var cleared = false

    init(override: Override = .none, refuses: Bool = false) {
        self.override = override
        self.refuses = refuses
    }

    func availableLimits() -> [Int] { [80, 85, 90, 95, 100] }
    func status() -> LimitStatus {
        let overridden = override == .permanent || (override == .clearable && !cleared)
        return overridden ? LimitStatus(limit: 98, mode: .on) : current
    }
    func setLimit(_ limit: Int) throws {
        if refuses { throw Refused() }
        current = LimitStatus(limit: limit, mode: limit == 100 ? .off : .on)
    }
    func turnOff() { cleared = true; current = LimitStatus(limit: 100, mode: .off) }
    func pause() { if !refuses { current = LimitStatus(limit: 100, mode: .paused) } }
}

private let noHelper = FileLowLimitStore(path: "/nonexistent/target")

private func makeLimiter(_ override: FakeBackend.Override = .none, refuses: Bool = false,
                         store: any LowLimitStore = noHelper) -> ChargeLimiter {
    ChargeLimiter(backend: FakeBackend(override: override, refuses: refuses), lowLimits: store, settleDelay: .zero)
}

@Test(arguments: [80, 85, 90, 95])
func appliesLimit(limit: Int) async throws {
    #expect(try await makeLimiter().apply(limit) == LimitStatus(limit: limit, mode: .on))
}

@Test func hundredTurnsLimitOff() async throws {
    #expect(try await makeLimiter().apply(100) == LimitStatus(limit: 100, mode: .off))
}

@Test(arguments: [0, 50, 79, 98, 101, 300, -1])
func rejectsUnsupportedLimit(limit: Int) async {
    await #expect(throws: LimitError.unsupportedLimit(limit, available: [80, 85, 90, 95, 100])) {
        try await makeLimiter().apply(limit)
    }
}

@Test func clearsLeftoverOverride() async throws {
    #expect(try await makeLimiter(.clearable).apply(80).limit == 80)
}

@Test func reportsLimitThatDidNotStick() async {
    await #expect(throws: LimitError.notApplied(requested: 80, actual: 98)) {
        try await makeLimiter(.permanent).apply(80)
    }
}

@Test func passesOnSystemRefusal() async {
    await #expect(throws: FakeBackend.Refused.self) { try await makeLimiter(refuses: true).apply(80) }
    await #expect(throws: LimitError.notPaused) { try await makeLimiter(refuses: true).pause() }
}

@Test func pausesAndResumes() async throws {
    let limiter = makeLimiter()
    try await limiter.apply(80)
    #expect(try await limiter.pause().mode == .paused)
    #expect(try await limiter.apply(80).mode == .on)
}

@Test func mapsRawModes() {
    #expect(LimitMode(raw: 0) == .off)
    #expect(LimitMode(raw: 1) == .on)
    #expect(LimitMode(raw: 3) == .paused)
    #expect(LimitMode(raw: 2) == .unknown(2))
}

@Test func parsesPowerSource() {
    let reading = BatteryReading(description: [
        kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 40, kIOPSMaxCapacityKey: 50,
        kIOPSPowerSourceStateKey: kIOPSACPowerValue, kIOPSIsChargingKey: true,
    ])
    #expect(reading == BatteryReading(percent: 80, onAC: true, isCharging: true))
    #expect(BatteryReading(description: [kIOPSTypeKey: kIOPSUPSType]) == nil)
}

@Test func summaryNamesTheReason() {
    let on = LimitStatus(limit: 80, mode: .on)
    #expect(BatteryReading(percent: 80, onAC: true, isCharging: false).summary(limit: on).contains("limit saxlayır"))
    #expect(BatteryReading(percent: 40, onAC: true, isCharging: false).summary(limit: on).contains("dolmur"))
    #expect(BatteryReading(percent: 80, onAC: false, isCharging: false).summary(limit: on).contains("batareyadan"))
}

@Test func sliderShowsOnlyAcceptedStops() {
    let native = [80, 85, 90, 95, 100]
    #expect(LimitStops.visible(available: native, current: 80) == [80, 85, 100])
    #expect(LimitStops.visible(available: native, current: 95) == [80, 85, 95, 100])
    #expect(LimitStops.visible(available: native, current: 98) == [80, 85, 100])
    #expect(LimitStops.visible(available: [], current: nil).isEmpty)
}

private func makeStore(_ content: String = "000") throws -> (FileLowLimitStore, String) {
    let path = NSTemporaryDirectory() + "target-\(UUID().uuidString)"
    try content.write(toFile: path, atomically: false, encoding: .utf8)
    return (FileLowLimitStore(path: path), path)
}

@Test(arguments: [60, 70])
func lowLimitKeepsSystemCeiling(limit: Int) async throws {
    let (store, _) = try makeStore()
    let limiter = makeLimiter(store: store)
    #expect(try await limiter.availableLimits().prefix(2) == [60, 70])
    #expect(try await limiter.apply(limit) == LimitStatus(limit: limit, mode: .on))
    #expect(try await limiter.status() == LimitStatus(limit: limit, mode: .on))
    #expect(store.read() == limit)
    #expect(try await limiter.apply(80).limit == 80)
    #expect(store.read() == nil)
}

@Test func pauseClearsLowLimit() async throws {
    let (store, _) = try makeStore()
    let limiter = makeLimiter(store: store)
    try await limiter.apply(60)
    #expect(try await limiter.pause().mode == .paused)
    #expect(store.read() == nil)
}

@Test func systemChangeClearsLowLimit() async throws {
    let (store, _) = try makeStore("060") // the fake system limit is 100, not the ceiling
    #expect(try await makeLimiter(store: store).status().limit == 100)
    #expect(store.read() == nil)
}

@Test(arguments: ["", "0", "60", "0600", "050", "080", "100", "-60", "abc", "06\n", "000"])
func helperIgnoresInvalidTarget(content: String) throws {
    #expect(try makeStore(content).0.read() == nil)
}

@Test func helperRefusesSymlink() throws {
    let (_, path) = try makeStore("060")
    try FileManager.default.createSymbolicLink(atPath: path + "-link", withDestinationPath: path)
    #expect(FileLowLimitStore(path: path + "-link").read() == nil)
}

@Test func cutsAtLimitAndReconnectsLower() {
    func cut(_ percent: Int?, isCut: Bool, target: Int? = 60, lid: Bool = false) -> Bool {
        LowLimit.shouldCut(target: target, percent: percent, lidClosed: lid, isCut: isCut)
    }
    #expect(cut(89, isCut: false) && cut(60, isCut: false))
    #expect(cut(58, isCut: true) && !cut(58, isCut: false))
    #expect(!cut(55, isCut: true) && !cut(5, isCut: true))
    #expect(!cut(nil, isCut: true) && !cut(89, isCut: true, target: nil))
    #expect(!cut(89, isCut: true, target: 20) && !cut(89, isCut: true, lid: true))
}
