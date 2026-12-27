import Foundation

enum DeriveThresholds {
    /// The share of a code's witnesses its claims must cover; below it the code stands for too
    /// many things.
    static let purity = 0.8

    /// Noise floor: below this share of a code's witnesses a meaning is not what the code is for.
    /// Low, as a style may draw a family with 1 mark; `stray` bounds it.
    static let noise = 0.02

    /// A rule the style never had needs this share of the witnesses, or a side-tag would earn one.
    static let ownRule = 0.25

    /// A claim standing only because nothing else claims the tag must cover this share of what
    /// carries it: 11 lift gates over crossings would put a gate on all 3500.
    static let drawnShare = 0.05

    /// A claim below this share of the strongest claim on the same meaning is a stray.
    static let stray = 0.2

    /// How much of the smaller code's elements must lie under the larger for both to be layers of
    /// 1 drawing.
    static let sameElements = 0.5

    /// Below this many identifications a code is too little seen rather than disputed.
    static let scarce = 6

    /// The fewest agreeing witnesses for a claim, however low the noise floor.
    static let fewestWitnesses = 3

    /// A zoomed-out stroke has a bar of its own: few elements survive a coarse zoom.
    static let fewestStroke = fewestWitnesses * 4

    /// The witnesses a meaning needs to lead a tag outright or earn a rule below the floor.
    static let fewestOutright = fewestWitnesses * 2

    /// The fewest led meanings for the mop-up verdict.
    static let fewestLed = 5

    /// The fewest members of 1 key on 1 code for a family rule.
    static let fewestFamily = 3

    /// Drops the zooms seen fewer than `fewestWitnesses` times, but keeps the most seen one.
    static func steadyZooms(_ resolutions: [Int: Int]) -> [Int: Int] {
        guard let most = resolutions.values.max() else { return resolutions }
        return resolutions.filter { $0.value >= fewestWitnesses || $0.value == most }
    }

    /// The zooms where more is seen than a few strays of what is seen at the best one.
    static func held(_ resolutions: [Int: Int]) -> Set<Int> {
        let least = noise * Double(resolutions.values.max() ?? 0)
        return Set(steadyZooms(resolutions).filter { Double($0.value) >= least }.keys)
    }

    static func paintsTheSame(_ one: Set<Int64>, _ other: Set<Int64>) -> Bool {
        let smaller = min(one.count, other.count)
        guard smaller > 0 else { return false }
        return Double(one.intersection(other).count) / Double(smaller) >= sameElements
    }
}
