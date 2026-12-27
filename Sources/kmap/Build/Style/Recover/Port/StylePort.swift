import Foundation

/// A borrowed look on kmap's numbers: the numbers stay and the drawings travel, their forest
/// picture onto our forest number. What their style never drew stays unpainted.
enum StylePort {
    /// What mkgmap makes itself, and the numbers of theirs for its pictures: contours, sea and
    /// background share their numbers; land on 0x27 takes their background.
    static let generatedTypes: [(kind: MapElementKind, ours: Int, theirs: Int)] = [
        (.line, 0x20, 0x20), (.line, 0x21, 0x21), (.line, 0x22, 0x22),
        (.polygon, seaCode, seaCode), (.polygon, 0x4a, 0x4a),
        (.polygon, backgroundCode, backgroundCode),
        (.polygon, 0x27, backgroundCode)
    ]

    /// The sea and the background, the 2 grounds with a level of their own.
    static let seaCode = 0x32
    static let backgroundCode = 0x4b

    /// Written by a ported palette for kmap's numbers: what it does not paint stays undrawn.
    static let forOurNumbers = "kmap:for-kmap-numbers"

    /// The meaning of a building another rule claims, among the evidence's tags.
    static let claimedBuilding = "building=* (claimed)"

    static func isForOurNumbers(_ source: TypSource) -> Bool {
        source.lines.contains { $0.trimmingCharacters(in: .whitespaces).hasSuffix(forOurNumbers) }
    }

    /// Whether a port lands on a generated number, drawn from the ground sections, not the port.
    static func landsOnGround(_ port: PortedCode) -> Bool {
        generatedTypes.contains { $0.kind == port.kind && $0.ours == port.ours }
    }

    static func drawn(_ ported: [PortedCode]) -> [PortedCode] { ported.filter { !landsOnGround($0) } }
}
