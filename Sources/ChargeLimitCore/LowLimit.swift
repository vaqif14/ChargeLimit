import Darwin
import SMCAdapter

/// Limits below 80%. macOS refuses them, so the root helper disconnects the
/// adapter at the limit and reconnects it a few percent lower.
public enum LowLimit {
    public static let allowed = [60, 70]
    /// macOS's own limit while a low limit is active: the ceiling if the helper stops.
    public static let ceiling = 80
    static let hysteresis = 5

    /// Whether the adapter should be cut. Anything uncertain means "connected".
    public static func shouldCut(target: Int?, percent: Int?, lidClosed: Bool, isCut: Bool) -> Bool {
        // With the lid closed, cutting power would put a docked Mac to sleep.
        guard let target, allowed.contains(target), let percent, !lidClosed else { return false }
        if percent >= target { return true }
        if percent <= target - hysteresis { return false }
        return isCut
    }

    public static var isAdapterCut: Bool { cl_adapter_read_cut() == 1 }
    public static var isSupported: Bool { cl_adapter_read_cut() >= 0 }
    public static func setAdapterCut(_ cut: Bool) -> Bool { cl_adapter_set_cut(cut) }
}

public protocol LowLimitStore: Sendable {
    var isInstalled: Bool { get }
    func read() -> Int?
    func write(_ target: Int?) throws
}

/// The one input the root helper takes from the user: a fixed three-digit file in a
/// root-owned folder. Anything except an allowed limit reads as "off".
public struct FileLowLimitStore: LowLimitStore {
    public static let systemPath = "/Library/Application Support/ChargeLimit/target"
    private let path: String

    public init(path: String = systemPath) { self.path = path }

    public var isInstalled: Bool { access(path, W_OK) == 0 }

    public func read() -> Int? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        var buffer = [UInt8](repeating: 0, count: 4)
        let count = Darwin.read(fd, &buffer, buffer.count)
        guard count == 3 else { return nil }
        return LowLimit.allowed.first { Array(Self.encode($0).utf8) == Array(buffer.prefix(3)) }
    }

    public func write(_ target: Int?) throws {
        let fd = open(path, O_WRONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw LimitError.helperUnavailable }
        defer { close(fd) }
        // Same length every time, so the helper never sees a half-written value.
        guard pwrite(fd, Self.encode(target ?? 0), 3, 0) == 3 else { throw LimitError.helperUnavailable }
    }

    private static func encode(_ value: Int) -> String { value == 0 ? "000" : "0\(value)" }
}
