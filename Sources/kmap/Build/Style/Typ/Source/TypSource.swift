import Foundation

/// The text form of a TYP. Read-only.
struct TypSource {
    let lines: [String]

    let familyID: Int?
    let productID: Int?
    let codePage: Int?

    let sections: [TypSection]

    /// A polygon missing here is never drawn.
    let drawOrder: [(code: Int, level: Int)]

    /// By kind, from a comment the compiler ignores: `; kmap:unstyled lines 0x01 0x02`.
    let deliberatelyUnstyled: [MapElementKind: Set<Int>]

    var text: String { lines.joined(separator: "\n") }

    var polygonsMissingFromDrawOrder: [Int] {
        let ordered = Set(drawOrder.map(\.code))
        return codes(.polygon).subtracting(ordered).sorted()
    }

    static func read(_ url: URL) -> TypSource? { TypText.read(url).map { parse($0.text) } }

    /// Line by line, as mkgmap reads it.
    static func parse(_ text: String) -> TypSource {
        var parser = TypSourceParser(text)
        return parser.parse()
    }

    func sections(_ kind: MapElementKind) -> [TypSection] {
        sections.filter { $0.kind == kind }
    }

    func section(_ kind: MapElementKind, _ code: Int) -> TypSection? {
        sections.first { $0.kind == kind && $0.code == code }
    }

    /// Nil without the section.
    func text(_ kind: MapElementKind, _ code: Int) -> [String]? {
        section(kind, code).map { Array(lines[$0.lines]) }
    }

    func codes(_ kind: MapElementKind) -> Set<Int> {
        Set(sections.filter { $0.kind == kind }.map(\.code))
    }

    /// With those left unpainted on purpose.
    func drawn(_ kind: MapElementKind) -> Set<Int> { codes(kind).union(deliberatelyUnstyled[kind] ?? []) }
}
