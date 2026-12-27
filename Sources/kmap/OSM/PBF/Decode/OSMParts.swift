import Foundation

struct OSMParts: OptionSet, Sendable {
    static let nodes = OSMParts(rawValue: 1)
    static let ways = OSMParts(rawValue: 2)
    static let relations = OSMParts(rawValue: 4)
    static let all: OSMParts = [.nodes, .ways, .relations]

    let rawValue: UInt8
}
