import Foundation

/// The tags of the first image, classic or BigTIFF. Values are read on demand.
struct GEDTM30Tags {
    /// Past these the header is damaged.
    private static let mostEntries = 1000
    private static let longestValue = 65536
    private static let mostTiles = 1 << 24

    let order: TIFFOrder
    private let file: any ByteSource
    private let table: Data
    /// Bytes of the field that holds a value, or its place where the value is longer.
    private let fieldSize: Int
    private let entries: [TIFFTag: (type: TIFFFieldType, count: Int, field: Int)]

    init(_ file: any ByteSource) async throws {
        let head = try await file.bytes(at: 0, count: 16)
        guard head.count >= 16, let order = TIFFOrder(opening: head),
            let version = TIFFVersion(rawValue: order.int(head, 2, 2))
        else { throw GEDTM30Trouble.notTIFF }
        let isBig = version == .big
        let at = Int64(isBig ? order.int(head, 8, 8) : order.int(head, 4, 4))
        guard GEDTM30Layout.offsets.contains(at) else { throw GEDTM30Trouble.notTIFF }
        let countSize = isBig ? 8 : 2, entrySize = isBig ? 20 : 12
        let count = order.int(try await file.bytes(at: at, count: countSize), 0, countSize)
        guard count > 0, count < Self.mostEntries else { throw GEDTM30Trouble.notTIFF }
        let table = try await file.bytes(at: at + Int64(countSize), count: count * entrySize)
        guard table.count == count * entrySize else { throw GEDTM30Trouble.notTIFF }

        var entries: [TIFFTag: (type: TIFFFieldType, count: Int, field: Int)] = [:]
        for entry in stride(from: 0, to: table.count, by: entrySize) {
            guard let tag = TIFFTag(rawValue: order.int(table, entry, 2)), entries[tag] == nil else { continue }
            guard let type = TIFFFieldType(rawValue: order.int(table, entry + 2, 2)), type.isRead(as: tag) else {
                throw GEDTM30Trouble.unsupported("tag \(tag.rawValue) has an unreadable value")
            }
            entries[tag] = (type, order.int(table, entry + 4, isBig ? 8 : 4), entry + (isBig ? 12 : 8))
        }
        self.order = order
        self.file = file
        self.table = table
        self.entries = entries
        fieldSize = isBig ? 8 : 4
    }

    func numbers(_ tag: TIFFTag) async throws -> [Double] {
        guard let type = entries[tag]?.type, let data = try await value(tag) else { return [] }
        return stride(from: 0, to: data.count, by: type.size).compactMap { order.number(data, $0, type: type) }
    }

    /// Nil where the file has no such tag.
    func whole(_ tag: TIFFTag) async throws -> Int? {
        guard let value = try await numbers(tag).first else { return nil }
        guard let whole = Int(exactly: value) else { throw GEDTM30Trouble.notTIFF }
        return whole
    }

    func required(_ tag: TIFFTag) async throws -> Int {
        guard let value = try await whole(tag) else { throw GEDTM30Trouble.unsupported("no tag \(tag.rawValue)") }
        return value
    }

    func text(_ tag: TIFFTag) async throws -> String? {
        guard let data = try await value(tag) else { return nil }
        return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }

    /// The place of a column of the tile index, which is too long to read whole.
    func column(_ tag: TIFFTag) throws -> GEDTM30Column {
        guard let entry = entries[tag], entry.type == .long || entry.type == .long8 else {
            throw GEDTM30Trouble.unsupported("tile index tag \(tag.rawValue)")
        }
        guard entry.count > 1, entry.count <= Self.mostTiles else { throw GEDTM30Trouble.unsupported("tile count") }
        let offset = Int64(order.int(table, entry.field, fieldSize))
        guard GEDTM30Layout.offsets.contains(offset) else { throw GEDTM30Trouble.unsupported("tile grid") }
        return GEDTM30Column(offset: offset, entrySize: entry.type.size, count: entry.count)
    }

    /// The bytes of a value, from the entry itself or from where it points.
    private func value(_ tag: TIFFTag) async throws -> Data? {
        guard let entry = entries[tag] else { return nil }
        guard (1...Self.longestValue).contains(entry.count) else { throw GEDTM30Trouble.notTIFF }
        let length = entry.type.size * entry.count
        let data =
            if length <= fieldSize {
                table.dropFirst(entry.field)
            } else {
                try await file.bytes(at: Int64(order.int(table, entry.field, fieldSize)), count: length)
            }
        guard data.count >= length else { throw GEDTM30Trouble.notTIFF }
        return Data(data.prefix(length))
    }
}
