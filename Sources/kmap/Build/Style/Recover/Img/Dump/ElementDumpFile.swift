import Foundation

/// A dump on disk, in the byte layout of a helper compiled against mkgmap.
struct ElementDumpFile {
    let url: URL

    /// Per element: 1 kind byte, type and vertex count as little-endian Int32, then each vertex as
    /// latitude and longitude Int32.
    func write(_ dump: ElementDump) throws {
        var out = Data()
        out.reserveCapacity(dump.elements.count * 9 + dump.cells.count * 8)
        func put(_ value: Int32) {
            withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) }
        }
        for (at, element) in dump.elements.enumerated() {
            out.append(UInt8(element.kind.slot))
            put(Int32(element.type))
            put(element.count)
            for cell in dump.chain(at) {
                put(Int32(bitPattern: UInt32(cell >> 32)))
                put(Int32(bitPattern: UInt32(cell & 0xFFFF_FFFF)))
            }
        }
        try FileTools.write(out, to: url)
    }

    func read() throws -> ElementDump {
        var dump = ElementDump()
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        data.withUnsafeBytes { raw in
            let end = raw.count
            var at = 0
            dump.elements.reserveCapacity(end / 48)
            dump.cells.reserveCapacity(end / 8)
            while at + 9 <= end {
                guard let kind = ElementKind(byte: raw.load(fromByteOffset: at, as: UInt8.self)) else {
                    break
                }
                let type = Int(
                    Int32(
                        littleEndian:
                            raw.loadUnaligned(fromByteOffset: at + 1, as: Int32.self)
                    )
                )
                let count = Int(
                    Int32(
                        littleEndian:
                            raw.loadUnaligned(fromByteOffset: at + 5, as: Int32.self)
                    )
                )
                at += 9
                guard count > 0, at + count * 8 <= end, dump.cells.count + count <= Int(Int32.max) else { break }
                let from = dump.cells.count
                for vertex in 0..<count {
                    let lat = Int32(
                        littleEndian:
                            raw.loadUnaligned(fromByteOffset: at + vertex * 8, as: Int32.self)
                    )
                    let lon = Int32(
                        littleEndian:
                            raw.loadUnaligned(fromByteOffset: at + vertex * 8 + 4, as: Int32.self)
                    )
                    dump.cells.append(GarminGrid.pack(latUnit: lat, lonUnit: lon))
                }
                at += count * 8
                dump.elements.append(
                    DumpedElement(
                        kind: kind,
                        type: type,
                        from: Int32(from),
                        count: Int32(count)
                    )
                )
            }
        }
        return dump
    }
}
