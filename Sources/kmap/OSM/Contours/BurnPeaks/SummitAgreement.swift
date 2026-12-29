/// Whether `ele` of a summit agrees with the ground.
struct SummitAgreement {
    /// The difference between `ele` and the ground allowed anywhere, in metres.
    private static let usualThreshold = 60.0
    /// The radius of the relief around a summit in metres, or `radius` if that is more.
    private static let surroundings = 300.0
    /// The part of the relief that the elevation may cut off a sharp summit. Of 800 summits higher
    /// than the ground of 2 sources, those that the other source confirms end there.
    private static let mostCutOff = 0.5
    /// The most that a top beside the node and closer to `ele` may rise, as a part of what is cut
    /// off at the node. Above it the node is on a slope. This share separates the same summits
    /// best.
    private static let mostRise = 0.5

    /// The difference allowed between `ele` and the highest ground within `radius` metres, in metres.
    /// Nil for the usual one, and more for a sharp summit.
    let threshold: Double?
    let radius: Double

    /// Whether `ele` is near the highest ground around, or above it where the relief is as sharp. A
    /// node on the slope of another top is misplaced.
    /// - Parameters:
    ///   - node: the highest ground at the summit itself.
    ///   - around: the lowest and the highest within so many metres.
    func holds(
        _ ele: Double,
        highest: Int,
        node: () -> Int?,
        around: (Double) -> ClosedRange<Int>?
    ) -> Bool {
        let above = ele - Double(highest)
        if let threshold { return abs(above) <= threshold }
        guard above >= -Self.usualThreshold, let node = node() else { return false }
        let cutOff = ele - Double(node)
        if cutOff <= Self.usualThreshold { return true }
        guard let around = around(max(radius, Self.surroundings)) else { return false }
        let top = around.upperBound, isCloser = abs(ele - Double(top)) < abs(above)
        if isCloser, Double(top - node) > cutOff * Self.mostRise { return false }
        return above <= max(Self.usualThreshold, Double(top - around.lowerBound) * Self.mostCutOff)
    }
}
