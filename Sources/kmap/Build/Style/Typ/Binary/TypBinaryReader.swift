import Foundation

/// Reads a compiled TYP by the layout of the writer in mkgmap (`uk.me.parabola.imgfmt.app.typ`).
struct TypBinaryReader {
    /// An index or the draw order: records of 1 size.
    private typealias Table = (position: Int, itemSize: Int, length: Int)
    /// The drawings of 1 kind.
    private typealias Section = (start: Int, length: Int)

    private static let largestTyp: Int64 = 64 << 20
    private static let headerLength = 0x5C

    private let data: [UInt8]
    private let codePage: Int

    static func read(_ url: URL) throws -> TypBinary {
        // Only a plain file of a few megabytes: a pipe would never end.
        let file = FileTools.resolvingLinks(url)
        guard FileTools.isRegularFile(file), FileTools.size(of: file) <= largestTyp else { throw TypReadError.notATyp }
        guard let data = try? Data(contentsOf: file) else { throw TypReadError.truncated }
        return try decode([UInt8](data))
    }

    static func decode(_ data: [UInt8]) throws -> TypBinary {
        guard data.count >= headerLength else { throw TypReadError.truncated }
        guard Array(data[2..<12]) == TypInfo.signature else { throw TypReadError.notATyp }

        var header = TypCursor(data, at: 0x15)
        func section() -> Section { (header.u4(), header.u4()) }
        func table() -> Table { (header.u4(), header.u2(), header.u4()) }
        let codePage = header.u2()
        let (pointData, lineData, polygonData) = (section(), section(), section())
        let familyID = header.u2()
        let productID = header.u2()
        let (pointIndex, lineIndex, polygonIndex) = (table(), table(), table())
        let drawOrder = table()

        let reader = TypBinaryReader(data: data, codePage: codePage)
        let typ = TypBinary(
            codePage: codePage,
            familyID: familyID,
            productID: productID,
            polygons: reader.elements(.polygon, index: polygonIndex, section: polygonData),
            lines: reader.elements(.line, index: lineIndex, section: lineData),
            points: reader.elements(.point, index: pointIndex, section: pointData),
            drawOrder: reader.drawOrder(drawOrder)
        )
        // Of a file cut short the drawings that remain are read. One without any would pass for empty.
        let isEmpty = [pointIndex, lineIndex, polygonIndex].allSatisfy { $0.length == 0 }
        guard isEmpty || !typ.all.isEmpty else { throw TypReadError.truncated }
        return typ
    }

    private func elements(_ kind: MapElementKind, index: Table, section: Section) -> [TypElement] {
        // A damaged index may name a drawing many times.
        var decoded: [Int: TypElement?] = [:]
        return entries(index: index, section: section).compactMap { entry in
            let element =
                decoded[entry.offset]
                ?? TypElementDecoder(data: data, kind: kind, offset: entry.offset, codePage: codePage)
                .decode(length: entry.length)
            decoded[entry.offset] = element
            guard var named = element else { return nil }
            named.type = entry.type
            named.subtype = entry.subtype
            return named
        }
    }

    /// The entries by offset. Each is `type << 5 | subtype` and an offset of `itemSize - 2` bytes.
    /// A drawing ends where the next one begins.
    private func entries(index: Table, section: Section) -> [(type: Int, subtype: Int, offset: Int, length: Int)] {
        // An offset has 1 to 4 bytes.
        guard index.itemSize >= 3, index.itemSize <= 6, index.length > 0 else { return [] }

        var raw: [(type: Int, subtype: Int, offset: Int)] = []
        for i in 0..<(index.length / index.itemSize) {
            var cursor = TypCursor(data, at: index.position + i * index.itemSize)
            guard cursor.has(index.itemSize) else { break }
            let packed = cursor.u2()
            let offset = cursor.un(index.itemSize - 2)
            guard offset >= 0, offset <= section.length else { continue }
            raw.append((packed >> 5, packed & 0x1F, offset))
        }
        raw.sort { $0.offset < $1.offset }

        var ends = [Int](repeating: section.length, count: raw.count)
        var next = section.length
        for i in raw.indices.reversed() {
            ends[i] = next
            if i > 0, raw[i - 1].offset != raw[i].offset { next = raw[i].offset }
        }
        return zip(raw, ends).map { entry, end in
            (entry.type, entry.subtype, section.start + entry.offset, end - entry.offset)
        }
    }

    /// Records of 5 bytes: a type and a mask of subtypes. A type of 0 ends a level.
    private func drawOrder(_ table: Table) -> [(code: Int, level: Int)] {
        guard table.itemSize >= 5, table.length > 0 else { return [] }
        var out: [(code: Int, level: Int)] = []
        var level = 1
        for i in 0..<(table.length / table.itemSize) {
            var cursor = TypCursor(data, at: table.position + i * table.itemSize)
            guard cursor.has(5) else { break }
            let type = cursor.u1()
            let subtypes = cursor.u4()
            if type == 0 {
                level += 1
            } else if subtypes == 0 {
                out.append((type, level))
            } else {
                // For an extended type the byte is the low one.
                for bit in 0..<32 where subtypes & (1 << bit) != 0 {
                    out.append((((0x100 | type) << 8) | bit, level))
                }
            }
        }
        return out
    }
}
