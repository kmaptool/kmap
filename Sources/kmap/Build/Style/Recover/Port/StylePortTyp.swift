import Foundation

/// The TYP of a ported look: their drawings on kmap's numbers.
extension StylePort {
    /// The ground where their style paints none: a fenix draws land without a fill black.
    static let paper = "#F4F4F0"
    static let paperAtNight = "#40403D"
    static let seaBlue = "#50A8F8"
    static let seaBlueAtNight = "#004C90"

    /// Mid-grey.
    static let darkBelow = 0.5

    /// Most of the lines and polygons it paints have night colours. The ground follows, or the 2
    /// would clash.
    static func paintsNight(_ typ: TypSource) -> Bool {
        let painted = typ.sections.filter { $0.kind != .point && $0.xpm != nil }
        guard !painted.isEmpty else { return false }
        return painted.filter { !$0.colourSlots.night.isEmpty }.count * 2 > painted.count
    }

    /// A style made for the dark has its dark colours by day, as a TYP has no night-only mode, and
    /// light paper would show as holes.
    static func drawsDark(_ typ: TypSource) -> Bool {
        let fills = typ.sections.filter { $0.kind == .polygon }
            .compactMap { $0.xpm?.dominantColour ?? $0.xpm?.colours.first ?? nil }
        guard !fills.isEmpty else { return false }
        return fills.filter { brightness(of: $0) < darkBelow }.count * 2 > fills.count
    }

    /// 0 black to 1 white, alpha left out, and 1 for anything unreadable.
    static func brightness(of colour: String) -> Double {
        let hex = colour.hasPrefix("#") ? String(colour.dropFirst()) : colour
        guard hex.count == 6 || hex.count == 8, let value = Int(hex.prefix(6), radix: 16) else { return 1 }
        let r = Double((value >> 16) & 0xff), g = Double((value >> 8) & 0xff)
        let b = Double(value & 0xff)
        return (0.299 * r + 0.587 * g + 0.114 * b) / 255
    }

    static func typ(
        from theirs: TypSource,
        ported: [Ported],
        familyID: Int?,
        productID: Int?,
        codePage: Int?,
        unstyled: [MapElementKind: Set<Int>] = [:],
        twinsAs: [(ours: Int, meaning: String, as: Int)] = []
    ) -> String {
        let markedEnds = ported.contains {
            $0.kind == .point && $0.ours == FerrataEndPass.code && theirs.section(.point, $0.theirs) != nil
        }
        var out = header(
            familyID: familyID,
            productID: productID,
            codePage: codePage,
            unstyled: unstyled,
            twinsAs: twinsAs
        )
        let ground = ground(from: theirs)
        out += ground.lines
        var drawOrder = ground.drawOrder
        let theirOrder = Dictionary(
            theirs.drawOrder.map { ($0.code, $0.level) },
            uniquingKeysWith: { a, _ in a }
        )

        // 2 sections for 1 number would leave the picture to chance.
        for port in ported where !Self.landsOnGround(port) {
            guard let section = theirs.section(port.kind, port.theirs) else { continue }
            out.append(
                "; \(port.meaning) - kmap 0x\(String(port.ours, radix: 16))"
                    + " drawn as their 0x\(String(port.theirs, radix: 16))"
                    + " (\(port.witnesses) seen)"
            )
            out.append(
                contentsOf: narrowed(
                    renumbered(
                        theirs.lines[section.lines],
                        to: port.ours,
                        kind: port.kind
                    ),
                    to: port.width
                )
            )
            out.append("")
            // Their levels, above the 2 of the background and the land.
            if port.kind == .polygon, let level = theirOrder[port.theirs] {
                drawOrder.append((port.ours, level + 3))
            }
        }
        if !markedEnds { out += ferrataEndSquare(cyrillic: !TypSource.keptByteForByte(codePage: codePage)) }
        if !drawOrder.isEmpty {
            out.append("[_drawOrder]")
            for entry in drawOrder.sorted(by: { ($0.level, $0.code) < ($1.level, $1.code) }) {
                out.append(String(format: "Type=0x%02x,%d", entry.code, entry.level))
            }
            out.append("[end]")
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// The id block, and the notes the build reads.
    private static func header(
        familyID: Int?,
        productID: Int?,
        codePage: Int?,
        unstyled: [MapElementKind: Set<Int>],
        twinsAs: [(ours: Int, meaning: String, as: Int)]
    ) -> [String] {
        var out: [String] = []
        // First, or the compiler stops at the first Cyrillic label. Not for labels kept in the
        // bytes of their page.
        if !TypSource.keptByteForByte(codePage: codePage) { out.append("; -*- coding: UTF-8 -*-") }
        out.append("; ported by kmap: the pictures of a borrowed style, on kmap's numbers")
        // A number left unpainted is meant to draw nothing.
        out.append("; " + Self.forOurNumbers)
        out.append("[_id]")
        if let familyID { out.append("FID=\(familyID)") }
        if let productID { out.append("ProductCode=\(productID)") }
        if let codePage { out.append("CodePage=\(codePage)") }
        out.append("[end]")
        out.append("")
        // Unpainted on purpose, as on their map.
        for kind in MapElementKind.allCases {
            guard let codes = unstyled[kind], !codes.isEmpty else { continue }
            let listed = codes.sorted().map { String(format: "0x%02x", $0) }.joined(separator: " ")
            out.append(
                "; kmap:unstyled \(kind.rawValue)s \(listed) - their map leaves these"
                    + " to the receiver, which draws them itself"
            )
        }
        if !unstyled.isEmpty { out.append("") }
        // For the road twins.
        for twin in twinsAs {
            out.append("; \(Self.twinAs) \(TypeMeaning.hex(twin.ours)) \(twin.meaning) \(TypeMeaning.hex(twin.as))")
        }
        if !twinsAs.isEmpty { out.append("") }
        return out
    }

    private static func ground(from theirs: TypSource) -> (lines: [String], drawOrder: [(code: Int, level: Int)]) {
        var out: [String] = []
        var drawOrder: [(code: Int, level: Int)] = []
        // mkgmap makes it and no OSM way is its source, so no evidence pairs it.
        for (kind, ours, theirsCode) in Self.generatedTypes {
            if let section = theirs.section(kind, theirsCode) {
                out.append(
                    "; the build's own \(kind.rawValue) 0x\(String(ours, radix: 16))"
                        + " - drawn as their 0x\(String(theirsCode, radix: 16))"
                )
                out.append(
                    contentsOf: renumbered(
                        theirs.lines[section.lines],
                        to: ours,
                        kind: kind
                    )
                )
            } else if kind == .polygon {
                // Theirs may be left to the device, ours not.
                let sea = ours == Self.seaCode
                let night = Self.paintsNight(theirs)
                let dark = Self.drawsDark(theirs)
                let byDay =
                    sea
                    ? (dark ? Self.seaBlueAtNight : Self.seaBlue)
                    : (dark ? Self.paperAtNight : Self.paper)
                out.append(
                    "; the build's own polygon 0x\(String(ours, radix: 16))"
                        + " - their style paints none, so kmap's own ground"
                )
                out.append("[_polygon]")
                out.append(String(format: "Type=0x%02x", ours))
                out.append(night ? "Xpm=\"0 0 2 0\"" : "Xpm=\"0 0 1 0\"")
                out.append("\"1 c \(byDay)\"")
                if night { out.append("\"2 c \(sea ? Self.seaBlueAtNight : Self.paperAtNight)\"") }
                out.append("[end]")
            } else {
                continue
            }
            out.append("")
            // On 1 level the land loses to the background on a fenix, and the map goes black.
            if kind == .polygon {
                // 0 the background alone, 1 the land and the overview's land, 2 the sea.
                let level = ours == Self.backgroundCode ? 0 : (ours == Self.seaCode ? 2 : 1)
                drawOrder.append((ours, level))
            }
        }
        return (out, drawOrder)
    }

    /// Only `LineWidth=` changes, and only down. The width of a bitmap is the picture.
    private static func narrowed(_ block: [String], to width: Int?) -> [String] {
        guard let width else { return block }
        return block.map { line in
            guard let (key, value) = TypSource.entry(of: line), key.caseInsensitiveCompare("LineWidth") == .orderedSame,
                let had = TypSource.decodedInteger(value), width < had
            else { return line }
            return "LineWidth=\(width)"
        }
    }

    /// The low byte of a point is its subtype, on a line of its own.
    private static func renumbered(
        _ block: ArraySlice<String>,
        to code: Int,
        kind: MapElementKind
    ) -> [String] {
        let type = kind == .point ? code >> 8 : code
        let subtype = kind == .point ? code & 0xff : 0
        var out: [String] = []
        var wroteSubtype = false
        for line in block {
            if TypSource.sets("Type", line) {
                out.append(String(format: "Type=0x%02x", type))
            } else if TypSource.sets("SubType", line) {
                out.append(String(format: "SubType=0x%02x", subtype))
                wroteSubtype = true
            } else {
                out.append(line)
            }
        }
        // Without it `Type=0x2a` is 0x2a, not 0x2a00.
        if kind == .point, !wroteSubtype,
            let at = out.firstIndex(where: { TypSource.sets("Type", $0) })
        {
            out.insert(String(format: "SubType=0x%02x", subtype), at: at + 1)
        }
        return out
    }

    /// The square of the reference TYP, so the place can be tapped.
    private static func ferrataEndSquare(cyrillic: Bool) -> [String] {
        let square = [
            "aaaaaaaaa", "abbbbbbba", "abbbbbbba", "abbaaabba", "abbaaabba", "abbaaabba",
            "abbbbbbba", "abbbbbbba", "aaaaaaaaa"
        ].map { "\"" + $0 + "\"" }
        let code = FerrataEndPass.code
        var out = ["[_point]", String(format: "Type=0x%02x", code >> 8), String(format: "SubType=0x%02x", code & 0xff)]
        out += ["DayXpm=\"9 9 2 1\"", "\"a c #F8FCF8\"", "\"b c #6E6A66\""] + square
        out.append("String=0x00,Via ferrata")
        if cyrillic { out.append("String=0x19,Виа феррата") }
        out += ["[end]", ""]
        return out
    }
}
