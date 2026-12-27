import Foundation

/// A meaning moved onto a number of its own.
struct WidenedNumber {
    static let all = [
        WidenedNumber(kind: .polygon, now: 0x5a, was: 0x4e),  // allotments, else orchard
        WidenedNumber(kind: .polygon, now: 0x0d, was: 0x0c),  // a quarry, else industrial ground
        WidenedNumber(kind: .polygon, now: 0x1b, was: 0x4e),  // a vineyard, else orchard
        WidenedNumber(kind: .polygon, now: 0x1e, was: 0x4f),  // heath, else scrub
        WidenedNumber(kind: .polygon, now: 0x2a, was: 0x55),  // grass and a meadow, else grassland
        WidenedNumber(kind: .polygon, now: 0x1f, was: nil),  // a mountain plateau
        WidenedNumber(kind: .polygon, now: 0x5b, was: nil),  // the floor under scrub
        WidenedNumber(kind: .polygon, now: 0x28, was: nil),  // a salt pond
        WidenedNumber(kind: .polygon, now: 0x29, was: nil),  // greenhouses
        WidenedNumber(kind: .polygon, now: ClaimedBuildingPass.code, was: nil),  // a building another rule claims
        WidenedNumber(kind: .polygon, now: 0x33, was: 0x19),  // a sports centre or a stadium, else pitch
        WidenedNumber(kind: .polygon, now: 0x34, was: 0x0c),  // a building site, else industrial ground
        WidenedNumber(kind: .polygon, now: 0x35, was: 0x0c),  // a landfill, else industrial ground
        WidenedNumber(kind: .line, now: 0x0e, was: 0x16),  // a path, else footway
        WidenedNumber(kind: .line, now: 0x0f, was: 0x16),  // steps, else footway
        WidenedNumber(kind: .line, now: 0x10, was: 0x06),  // a living street, else minor road
        WidenedNumber(kind: .line, now: 0x31, was: 0x17),  // a row of trees, else fence
        WidenedNumber(kind: .line, now: 0x32, was: nil),  // a city wall
        WidenedNumber(kind: .line, now: 0x33, was: 0x1f),  // a canal, else river
        WidenedNumber(kind: .line, now: 0x34, was: 0x18),  // a drain, else stream
        WidenedNumber(kind: .line, now: 0x35, was: 0x18),  // a ditch, else stream
        WidenedNumber(kind: .line, now: 0x2f, was: nil),  // a building's outline
        WidenedNumber(kind: .line, now: 0x36, was: 0x14),  // a tram, else railway
        WidenedNumber(kind: .line, now: 0x39, was: 0x37),
        WidenedNumber(kind: .line, now: 0x3a, was: 0x37),
        WidenedNumber(kind: .line, now: 0x3b, was: 0x37),
        WidenedNumber(kind: .line, now: 0x3c, was: 0x37),
        WidenedNumber(kind: .line, now: 0x3d, was: 0x37),
        WidenedNumber(kind: .line, now: 0x38, was: 0x25),  // a cable car, else lift
        WidenedNumber(kind: .line, now: 0x3e, was: 0x17),  // a hedge, else fence
        WidenedNumber(kind: .line, now: 0x3f, was: 0x17),  // an abandoned railway, else fence
        WidenedNumber(kind: .line, now: 0x10900, was: 0x27),  // a taxiway, else runway
        WidenedNumber(kind: .point, now: 0x0d00, was: 0x0b00),  // a hamlet, else locality
        WidenedNumber(kind: .point, now: 0x6608, was: 0x6411),  // a tower, else mast
        WidenedNumber(kind: .point, now: 0x6609, was: 0x6411),  // a mast, else pylon
        WidenedNumber(kind: .point, now: 0x2c10, was: 0x2c02)  // a ruin, a dig, a bunker, else museum
    ]

    let kind: MapElementKind
    let now: Int
    /// Nil for a layer that is new.
    let was: Int?
}
