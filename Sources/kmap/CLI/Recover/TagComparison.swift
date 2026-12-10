import Foundation

struct TagComparison {
    static let fewestCompared = 6
    /// A code with under 1 part in this many of a tag is a stray.
    static let strayBelow = 10

    private(set) var same = 0
    private(set) var different: [(tag: String, theirs: String, ours: String)] = []
    private(set) var missing: [(tag: String, theirs: String, count: Int)] = []

    /// With a TYP on both maps, tags compare by what is seen, not by number. A tag neither shows
    /// agrees; one the receiver draws on both agrees by number.
    init(
        original: RecoveryReport,
        rebuilt: RecoveryReport,
        theirTyp: TypSource?,
        ourTyp: TypSource?
    ) {
        for (tag, theirCodes) in original.codesByTag.sorted(by: { $0.key < $1.key }) {
            let witnesses = theirCodes.values.reduce(0, +)
            guard witnesses >= Self.fewestCompared else { continue }
            let theirTop = Self.top(theirCodes)
            let ourTop = Self.top(rebuilt.codesByTag[tag] ?? [:])
            // Compared only where the rebuilt map's ground carries the tag: 2 maps over 2 grounds
            // share styles, not dachas.
            if ourTop.isEmpty, (rebuilt.groundTags[tag] ?? 0) < Self.fewestCompared { continue }
            let theirs = theirTop.map(\.0).joined(separator: ",")
            let ours = ourTop.map(\.0).joined(separator: ",")
            // A settlement is drawn by the receiver on both maps, whatever number each gives it.
            if theirTop.contains(where: { Self.isCity($0.0) }), ourTop.contains(where: { Self.isCity($0.0) }) {
                same += 1
                continue
            }
            let shareACode = ourTop.contains { mine in theirTop.contains { $0.0 == mine.0 } }
            guard let theirTyp, let ourTyp else {
                if ourTop.isEmpty {
                    missing.append((tag, theirs, witnesses))
                } else if shareACode {
                    same += 1
                } else {
                    different.append((tag, theirs, ours))
                }
                continue
            }
            let wanted = theirTop.map { (code: $0.0, look: Self.look(of: $0.0, in: theirTyp)) }
            let got = ourTop.map { (code: $0.0, look: Self.look(of: $0.0, in: ourTyp)) }
            if Self.agree(wanted, got) {
                same += 1
            } else if ourTop.isEmpty {
                missing.append((tag, theirs, witnesses))
            } else {
                different.append((tag, theirs + Self.note(wanted), ours + Self.note(got)))
            }
        }
    }

    /// A picture both sides draw settles it. With no picture on either side, both show nothing, or
    /// the receiver draws a number they share. A tag the rebuilt map leaves out shows nothing.
    private static func agree(_ wanted: [(code: String, look: TagLook)], _ got: [(code: String, look: TagLook)]) -> Bool
    {
        let theirs = wanted.compactMap(\.look.picture)
        let ours = got.compactMap(\.look.picture)
        guard theirs.isEmpty, ours.isEmpty else { return ours.contains { theirs.contains($0) } }
        let theirDevice = wanted.filter { $0.look == .device }.map(\.code)
        let ourDevice = got.filter { $0.look == .device }.map(\.code)
        if theirDevice.isEmpty || ourDevice.isEmpty { return theirDevice.isEmpty && ourDevice.isEmpty }
        return ourDevice.contains { theirDevice.contains($0) }
    }

    private static func note(_ side: [(code: String, look: TagLook)]) -> String {
        if side.contains(where: { $0.look.picture != nil }) { return "" }
        return side.contains { $0.look == .device } ? " (unpainted)" : " (clear)"
    }

    private static func top(_ codes: [String: Int]) -> [(String, Int)] {
        let total = codes.values.reduce(0, +)
        return codes.sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .filter { $0.value * strayBelow >= total }
    }

    private static func isCity(_ key: String) -> Bool {
        guard let (kind, code) = PortKeys.read(key), kind == .point else { return false }
        return GarminStandard.cityTypes.contains(code)
    }

    /// What a code shows under a TYP. A line or area whose section draws nothing is clear, as is
    /// an area left out of the draw order; a blank icon is the name alone.
    private static func look(of key: String, in typ: TypSource) -> TagLook {
        guard let (kind, code) = PortKeys.read(key) else { return .device }
        if kind == .polygon, !typ.drawOrder.isEmpty, !typ.drawOrder.contains(where: { $0.code == code }) {
            return .clear
        }
        guard let section = typ.section(kind, code) else { return .device }
        guard kind == .point || PortCoverage.draws(section) else { return .clear }
        return (section.dayXpm ?? section.xpm).map { .picture($0) } ?? .device
    }
}
