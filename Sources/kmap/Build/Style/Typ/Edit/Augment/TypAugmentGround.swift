import Foundation

/// The ground layers of a borrowed TYP: tints under woods, and open ground over them.
extension TypAugment {
    /// The tints under a wood: a residential area, a village, a suburb, the grounds of a hotel or a
    /// camp. OSM draws a wood across a settlement without a hole in either, and the wood is what is
    /// there.
    static let groundTints = [0x10, 0x03, 0x02, 0x21]

    /// What is drawn over a ground tint: a wood, which is its floor and 3 kinds, and an orchard.
    static let woods = [0x59, 0x50, 0x57, 0x58, 0x4e]

    /// The covers that a ground tint stays over, as a village stands in them: scrub and its floor,
    /// vineyards, allotments, fields, farms, grass, heath, plateaux, tundra, sand and ice.
    static let openCovers: Set<Int> = [
        0x4f, 0x5b, 0x1b, 0x5a, 0x1c, 0x26, 0x2a, 0x55, 0x1e, 0x1f, 0x52, 0x53, 0x4d
    ]

    /// Without the orchard: open ground may lie on it and still show.
    static let forest = [0x59, 0x50, 0x57, 0x58]

    /// Open ground that OSM draws across a wood without a hole: a glade, scrub, heath, a field. On
    /// a larger wood it takes a 2nd number, a copy of its picture on a level over the woods; a
    /// patched mkgmap chooses the shapes. `step` is the level over the woods, the floor of scrub
    /// the lowest.
    static let liftedOverWoods: [(code: Int, step: Int)] = [
        (0x5b, 0), (0x4f, 1), (0x2a, 1), (0x55, 1), (0x1e, 1), (0x1c, 1)
    ]

    /// Where a copy's number is looked for.
    static let copyNumbers = 0x5c...0x7f

    /// Copies of the pictures of open ground on free numbers, over the woods in `text`. None where
    /// the style has no woods.
    static func liftOpenGround(
        in source: TypSource,
        text: inout String,
        rules: URL?,
        moved: [MapElementKind: [Int: Int]]
    ) -> (copies: [(code: Int, text: String)], shapeLift: String?) {
        var copies: [(code: Int, text: String)] = []
        var shapeLift: String?
        var taken = numbersInUse(.polygon, by: rules).union(moved[.polygon].map { Set($0.values) } ?? [])
        var pairs: [(from: Int, to: Int, step: Int)] = []
        for open in liftedOverWoods {
            // The nearest free number over those in use, not one from the top of the range, which
            // no receiver is known to draw.
            guard let section = source.section(.polygon, open.code),
                let free = copyNumbers.first(where: {
                    source.section(.polygon, $0) == nil && !taken.contains($0)
                })
            else { continue }
            taken.insert(free)
            pairs.append((open.code, free, open.step))
            let copy = source.lines[section.lines].map { line in
                typeCode(of: line) == nil ? line : TypEdit.indentation(of: line) + "Type=" + TypeMeaning.hex(free)
            }
            copies.append((free, copy.joined(separator: "\n")))
        }
        let held = forest.filter { code in source.drawOrder.contains { $0.code == code } }
        var liftLines = text.components(separatedBy: "\n")
        if !pairs.isEmpty, !held.isEmpty,
            TypEdit.layOverWoods(&liftLines, lifted: pairs.map { ($0.to, $0.step) }, woods: woods)
        {
            text = liftLines.joined(separator: "\n")
            shapeLift =
                "--x-shape-lift="
                + pairs.map { TypeMeaning.hex($0.from) + ">" + TypeMeaning.hex($0.to) }.joined(separator: ",")
                + ":" + held.map(TypeMeaning.hex).joined(separator: ",")
        } else {
            copies = []
        }
        return (copies, shapeLift)
    }
}
