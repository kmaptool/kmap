import Foundation

enum WaterTags {
    static let keys = KnownWords<WaterKey>([
        ("natural", .natural), ("landuse", .landuse), ("waterway", .waterway)
    ])

    /// Water mapped as an area. A wetland is ground, and a glacier has its contours.
    static func areWater(_ key: WaterKey, value: String) -> Bool {
        switch key {
        case .natural: value == "water"
        case .landuse: value == "reservoir" || value == "basin"
        case .waterway: value == "riverbank" || value == "dock"
        }
    }
}
