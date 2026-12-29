import Foundation

/// Copies of open ground on free numbers, drawn over the woods.
///
/// OSM draws a glade across a wood without a hole in it, so the wood would cover it. The patched
/// mkgmap gives the copy to the shapes on a larger wood.
struct OpenGround {
    /// Scrub with its floor, heath, grass, fields. `step` is the level over the woods.
    static let kinds: [(code: Int, step: Int)] = [
        (0x5b, 0), (0x4f, 1), (0x2a, 1), (0x55, 1), (0x1e, 1), (0x1c, 1)
    ]

    /// The nearest free one is taken, as no device is known to draw those at the top.
    private static let numbers = 0x5c...0x7f

    private let copies: [(from: Int, to: Int, step: Int, section: [String])]
    /// The woods in the draw order of the style.
    private let woods: [Int]

    /// Nil without open ground, a wood or a free number in the style.
    /// - Parameter moved: the marks of kmap on new numbers.
    init?(in source: TypSource, rules: URL?, moved: [MapElementKind: [Int: Int]]) {
        var taken = RuleNumbers.inUse(.polygon, by: rules)
            .union(source.codes(.polygon))
            .union(moved[.polygon].map { Set($0.values) } ?? [])
        copies = Self.kinds.compactMap { code, step in
            guard let section = source.section(.polygon, code),
                let free = Self.numbers.first(where: { !taken.contains($0) })
            else { return nil }
            taken.insert(free)
            let copy = source.lines[section.lines].map { line in
                TypSyntax.typeCode(of: line) == nil
                    ? line : TypSyntax.indentation(of: line) + "Type=" + TypeMeaning.hex(free)
            }
            return (code, free, step, copy)
        }
        woods = GroundLayers.forest.filter { code in source.drawOrder.contains { $0.code == code } }
        if copies.isEmpty || woods.isEmpty { return nil }
    }

    var levels: [(code: Int, step: Int)] { copies.map { ($0.to, $0.step) } }

    /// For mkgmap: each fill with its copy, then the woods.
    var option: String {
        "--x-shape-lift="
            + copies.map { TypeMeaning.hex($0.from) + ">" + TypeMeaning.hex($0.to) }.joined(separator: ",")
            + ":" + woods.map(TypeMeaning.hex).joined(separator: ",")
    }

    /// - Parameter byteForByte: without the lines that the page has no letters for.
    func sections(byteForByte: Bool) -> [String] {
        copies.map { copy in
            copy.section.filter { line in !byteForByte || line.unicodeScalars.allSatisfy { $0.value <= 0xFF } }
                .joined(separator: "\n")
        }
    }
}
