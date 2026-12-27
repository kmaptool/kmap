import Foundation

/// Of the box round all the tiles and their bands. What is beyond it on 1 side as a whole neither
/// crosses nor encloses a tile.
struct MapSides: OptionSet {
    static let north = MapSides(rawValue: 1), south = MapSides(rawValue: 2)
    static let east = MapSides(rawValue: 4), west = MapSides(rawValue: 8)
    static let all: MapSides = [.north, .south, .east, .west]

    let rawValue: UInt8
}
