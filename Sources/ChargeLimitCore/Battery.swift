import Foundation
import IOKit
import IOKit.ps

public struct BatteryReading: Equatable, Sendable {
    public let percent: Int
    public let onAC: Bool
    public let isCharging: Bool

    public init(percent: Int, onAC: Bool, isCharging: Bool) {
        self.percent = percent
        self.onAC = onAC
        self.isCharging = isCharging
    }

    init?(description: [String: Any]) {
        guard description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = description[kIOPSCurrentCapacityKey] as? Int,
              let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 else { return nil }
        percent = Int((Double(current) / Double(max) * 100).rounded())
        onAC = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
    }

    public static func current() -> BatteryReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        return sources.lazy.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }.compactMap(BatteryReading.init(description:)).first
    }

    public static var isLidClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)
        return value?.takeRetainedValue() as? Bool ?? false
    }

    public func summary(limit: LimitStatus?) -> String {
        "\(percent)% · \(detail(limit: limit))"
    }

    public func detail(limit: LimitStatus?) -> String {
        if isCharging { return "şarj olunur" }
        if !onAC { return "batareyadan işləyir" }
        if let limit, limit.mode == .on, percent >= limit.limit - 5 {
            return "\(limit.limit)% limit saxlayır, şarj olunmur"
        }
        return "şarjdadır, dolmur"
    }
}
