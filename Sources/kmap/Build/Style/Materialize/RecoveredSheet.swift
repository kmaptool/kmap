import Foundation

/// The sheet of a recovered style, with the numbers that its TYP has a picture for.
struct RecoveredSheet {
    let text: String
    let pictures: [MapElementKind: Set<Int>]

    init(text: String, typ: TypSource?) {
        self.text = text
        let drawn = (typ?.sections ?? []).filter { PortCoverage.draws($0) }
        pictures = Dictionary(grouping: drawn, by: \.kind).mapValues { Set($0.map(\.code)) }
    }

    var fingerprint: String {
        let drawn = pictures.map { "\($0.key.rawValue)=\($0.value.sorted())" }.sorted().joined(separator: ";")
        return "\(TypLibrary.fingerprint(Data((text + "\n" + drawn).utf8)))"
    }
}
