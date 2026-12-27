/// Whether a number of ours is painted by their TYP, and as we mean it.
struct TheirPaint {
    let typDefined: [ElementKind: Set<Int>]
    var verdicts: [String: CodeVerdict] = [:]

    /// Their TYP not painting the number settles it. Where they paint it, only the witnesses can
    /// show another meaning.
    func stands(_ type: Int, _ kind: ElementKind) -> Bool {
        covers(type, kind) && verdicts[DeriveKeys.code(kind, type)]?.agrees != false
    }

    /// No TYP paints a settlement: the device draws it.
    func covers(_ type: Int, _ kind: ElementKind) -> Bool {
        // A point code below 0x100 is a bare type; the TYP folds the subtype in.
        let painted = kind == .point && type < 0x100 ? type << 8 : type
        return typDefined[kind]?.contains(painted) == true
            || kind == .point && GarminStandard.cityTypes.contains(painted)
    }
}
