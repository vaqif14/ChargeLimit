import Foundation
import PowerUIBridge

public enum LimitMode: Equatable, Sendable {
    case off
    case on
    case paused
    case unknown(Int)

    init(raw: Int) {
        switch raw {
        case 0: self = .off
        case 1: self = .on
        case 3: self = .paused
        default: self = .unknown(raw)
        }
    }
}

public struct LimitStatus: Equatable, Sendable {
    public let limit: Int
    public let mode: LimitMode

    public init(limit: Int, mode: LimitMode) {
        self.limit = limit
        self.mode = mode
    }
}

public enum LimitError: LocalizedError, Equatable {
    case unsupportedLimit(Int, available: [Int])
    case notApplied(requested: Int, actual: Int)
    case notPaused
    case helperUnavailable

    public var errorDescription: String? {
        switch self {
        case let .unsupportedLimit(limit, available):
            let list = available.map { "\($0)%" }.joined(separator: ", ")
            return "macOS \(limit)% limitini dəstəkləmir. Mümkün olanlar: \(list)."
        case let .notApplied(requested, actual):
            return "\(requested)% tətbiq olunmadı, sistemdə \(actual)% qaldı. Başqa batareya proqramı limiti dəyişir."
        case .notPaused:
            return "Limit müvəqqəti dayandırılmadı."
        case .helperUnavailable:
            return "60 və 70% üçün helper quraşdırılmayıb."
        }
    }
}

/// Low-level calls to the system. Split out so the logic can be tested without hardware.
public protocol ChargeBackend {
    func availableLimits() throws -> [Int]
    func status() throws -> LimitStatus
    func setLimit(_ limit: Int) throws
    func turnOff() throws
    func pause() throws
}

public struct SystemChargeBackend: ChargeBackend {
    private let bridge: CLPowerUIBridge

    public init() throws { bridge = try CLPowerUIBridge(clientName: "ChargeLimit") }

    public func availableLimits() throws -> [Int] {
        try bridge.availableLimits().map(\.intValue).sorted()
    }

    public func status() throws -> LimitStatus {
        LimitStatus(limit: try bridge.limit().intValue,
                    mode: LimitMode(raw: try bridge.state().intValue))
    }

    public func setLimit(_ limit: Int) throws { try bridge.setLimit(UInt8(limit)) }
    public func turnOff() throws { try bridge.turnOff() }
    public func pause() throws { try bridge.pause() }
}

/// Applies limits and confirms each one by reading it back: macOS can report
/// success while an override set by another app stays in force.
public actor ChargeLimiter {
    private let backend: any ChargeBackend
    private let lowLimits: any LowLimitStore
    private let settleDelay: Duration

    public init(backend: sending any ChargeBackend, lowLimits: any LowLimitStore = FileLowLimitStore(),
                settleDelay: Duration = .milliseconds(400)) {
        self.backend = backend
        self.lowLimits = lowLimits
        self.settleDelay = settleDelay
    }

    public func availableLimits() throws -> [Int] {
        (lowLimits.isInstalled ? LowLimit.allowed : []) + (try backend.availableLimits())
    }

    /// Also drops the low limit when the system one was changed elsewhere, for
    /// example by "Charge to Full Now" in the Battery menu.
    public func status() throws -> LimitStatus {
        let system = try backend.status()
        guard let low = lowLimits.read() else { return system }
        guard Self.matches(system, LowLimit.ceiling) else {
            try lowLimits.write(nil)
            return system
        }
        return LimitStatus(limit: low, mode: .on)
    }

    @discardableResult
    public func apply(_ limit: Int) async throws -> LimitStatus {
        let available = try availableLimits()
        guard available.contains(limit) else {
            throw LimitError.unsupportedLimit(limit, available: available)
        }
        let isLow = LowLimit.allowed.contains(limit)
        if !isLow, lowLimits.isInstalled { try lowLimits.write(nil) }
        let status = try await applySystem(isLow ? LowLimit.ceiling : limit)
        guard isLow else { return status }
        try lowLimits.write(limit)
        return LimitStatus(limit: limit, mode: .on)
    }

    private func applySystem(_ limit: Int) async throws -> LimitStatus {
        try backend.setLimit(limit)
        var status = try await settledStatus()
        if !Self.matches(status, limit) {
            // Clearing the limit first drops a leftover override.
            try backend.turnOff()
            try backend.setLimit(limit)
            status = try await settledStatus()
        }
        guard Self.matches(status, limit) else {
            throw LimitError.notApplied(requested: limit, actual: status.limit)
        }
        return status
    }

    /// Lets the battery fill to 100% now; macOS restores the limit the next day.
    @discardableResult
    public func pause() async throws -> LimitStatus {
        if lowLimits.isInstalled { try lowLimits.write(nil) }
        try backend.pause()
        let status = try await settledStatus()
        guard status.mode == .paused else { throw LimitError.notPaused }
        return status
    }

    private func settledStatus() async throws -> LimitStatus {
        try await Task.sleep(for: settleDelay)
        return try backend.status()
    }

    private static func matches(_ status: LimitStatus, _ limit: Int) -> Bool {
        status.limit == limit && (limit == 100 || status.mode == .on)
    }
}
