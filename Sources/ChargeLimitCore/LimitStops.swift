/// The stops shown on the slider.
public enum LimitStops {
    public static let preferred = [60, 70, 80, 85, 100]

    /// Preferred stops this Mac accepts, plus the current limit if it was set elsewhere.
    public static func visible(available: [Int], current: Int?) -> [Int] {
        var stops = Set(preferred).intersection(available)
        if let current, available.contains(current) { stops.insert(current) }
        return stops.sorted()
    }
}
