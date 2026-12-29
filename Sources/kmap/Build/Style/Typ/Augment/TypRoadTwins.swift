import Foundation

/// Gives every road of a TYP a twin: a plain line with the look of the road. The road becomes
/// clear.
enum TypRoadTwins {
    /// The first block free in the TYP and in the rules is used.
    static let bases = [0x11f00, 0x11e00, 0x11d00, 0x11c00, 0x11b00]
    /// Of an extended number.
    private static let largestSubtype = 0x1f

    /// Edits the TYP copy of a build in place.
    /// - Returns: road code to twin code for the roads the TYP draws.
    static func add(to typ: URL, roads: Set<Int>, taken: Set<Int>) -> [Int: Int] {
        guard let data = try? Data(contentsOf: typ) else { return [:] }
        let read = TypText(decoding: [UInt8](data))
        let source = TypSource.parse(read.text)
        let drawn = source.sections(.line).filter { roads.contains($0.code) && $0.code <= largestSubtype }
        let used = source.codes(.line).union(taken)
        guard !drawn.isEmpty,
            let base = bases.first(where: { base in drawn.allSatisfy { !used.contains(base | $0.code) } })
        else { return [:] }
        let out = twinned(drawn, in: source.lines, base: base)
        let bytes = TypEncoder.bytes(of: out, declaring: true, byteForByte: read.byteForByte)
        guard (try? FileTools.write(bytes, to: typ)) != nil else { return [:] }
        return Dictionary(drawn.map { ($0.code, base | $0.code) }, uniquingKeysWith: { first, _ in first })
    }

    private static func twinned(_ drawn: [TypSection], in source: [String], base: Int) -> String {
        var lines = source
        var twins: [String] = []
        // Bottom up, so the line numbers above stay valid.
        for section in drawn.sorted(by: { $0.lines.lowerBound > $1.lines.lowerBound }) {
            let road = Array(lines[section.lines])
            twins.insert(twin(of: road, code: base | section.code), at: 0)
            let labels = road.filter { key(of: $0).hasPrefix("string") }
            lines.replaceSubrange(section.lines, with: EmptySection.lines(.line, section.code, labels: labels))
        }
        var out = lines.joined(separator: "\n")
        if !out.hasSuffix("\n") { out += "\n" }
        out += "\n; Road twins added by kmap: the road is transparent, its twin wears its look.\n\n"
        return out + twins.joined(separator: "\n\n") + "\n"
    }

    private static func twin(of road: [String], code: Int) -> String {
        var twin = road.map { key(of: $0) == "type" ? "Type=" + TypeMeaning.hex(code) : $0 }
        if twin.last?.trimmingCharacters(in: .whitespaces).lowercased() != "[end]" { twin.append("[end]") }
        return twin.joined(separator: "\n")
    }

    private static func key(of line: String) -> String { TypSyntax.entry(of: line)?.key.lowercased() ?? "" }
}
