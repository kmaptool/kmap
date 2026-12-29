import Foundation

/// 1 style for the editor. Read-only.
struct StyleDocument {
    /// The vocabulary every style's list is completed with.
    private static let referenceRules = RuleSetIndex.read(styleDirectory: StyleFolders.base) ?? RuleSetIndex()

    let style: MapStyle
    let availability: TypAvailability
    let source: TypSource?
    let rules: RuleSetIndex?
    let sourceURL: URL?

    var familyID: Int { source?.familyID ?? style.familyID }
    var productID: Int { source?.productID ?? style.productID }
    var codePage: Int? { source?.codePage }

    var isReadable: Bool { source != nil }

    /// A build writes a built-in again, so editing needs a copy in the library.
    var isEditable: Bool {
        guard source != nil, let url = sourceURL else { return false }
        return TypLibrary.mayWrite(to: url)
    }

    /// A polygon missing from `[_drawOrder]` is not drawn at all.
    var polygonsNeverDrawn: [Int] { source?.polygonsMissingFromDrawOrder ?? [] }

    /// Never throws: a style with a compiled TYP or none gives a thinner document.
    static func load(_ style: MapStyle) -> StyleDocument {
        let isText = style.typURL?.pathExtension.lowercased() == "txt"
        let source = isText ? style.typURL.flatMap { TypSource.read($0) } : nil
        return StyleDocument(
            style: style,
            availability: source != nil ? .source : style.typURL == nil || isText ? .none : .binary,
            source: source,
            rules: style.styleDirectory.flatMap { RuleSetIndex.read(styleDirectory: $0) },
            sourceURL: style.typURL
        )
    }

    /// From the current file. A style whose file does not open any more stays as it was.
    func reloaded() -> StyleDocument {
        let now = Self.load(style)
        return now.isReadable ? now : self
    }

    /// With every free plain code. Extended codes are thousands and are typed by hand.
    func rows(_ kind: MapElementKind, russian: Bool = false) -> [StyleTypeRow] {
        let emitted = rules?.codes(kind) ?? []
        let styled = source?.codes(kind) ?? []
        var codes = emitted.union(styled)
        // A meaning this style's rules dropped is still shown.
        codes.formUnion(Self.referenceRules.codes(kind))
        switch kind {
        case .line:
            codes.formUnion(0x01...0x3f)
        case .polygon:
            codes.formUnion(0x01...0x7f)
        case .point:
            // 1 free row per type byte with no subtype in use.
            let usedTypes = Set(codes.map { $0 > 0xFF ? $0 >> 8 : $0 })
            for type in 0x01...0x7f where !usedTypes.contains(type) {
                codes.insert(type << 8)
            }
        }
        return codes.sorted().map { code in
            StyleTypeRow(
                kind: kind,
                code: code,
                meaning: rules?.meaning(kind, code),
                reference: Self.referenceRules.meaning(kind, code),
                section: source?.section(kind, code)
            )
        }
    }

    func coverage(_ kind: MapElementKind) -> StyleCoverage {
        let emitted = rules?.codes(kind) ?? []
        let styled = source?.codes(kind) ?? []
        let intended = source?.deliberatelyUnstyled[kind] ?? []
        let missing = emitted.subtracting(styled)
        return StyleCoverage(
            kind: kind,
            both: emitted.intersection(styled).count,
            unstyled: missing.subtracting(intended).sorted(),
            deliberate: missing.intersection(intended).sorted(),
            unused: styled.subtracting(emitted).sorted()
        )
    }

    func isDeliberatelyUnstyled(_ kind: MapElementKind, _ code: Int) -> Bool {
        source?.deliberatelyUnstyled[kind]?.contains(code) ?? false
    }
}
