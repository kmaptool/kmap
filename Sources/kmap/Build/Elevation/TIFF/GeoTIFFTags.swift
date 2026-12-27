import Foundation

/// The tags of a classic TIFF, each as the numbers it holds.
struct GeoTIFFTags {
    private static let mostNumbers = 1 << 22
    private static let entrySize = 12

    private let values: [TIFFTag: [Double]]
    private let texts: [TIFFTag: String]

    /// Of 2 tags of a kind the first one counts. One that does not read is refused: without it
    /// the samples would be taken for another kind.
    init(_ data: Data, order: TIFFOrder) throws {
        let directory = order.int(data, 4, 4)
        guard directory + 2 <= data.count else { throw GeoTIFFTrouble.truncated }
        var values: [TIFFTag: [Double]] = [:], texts: [TIFFTag: String] = [:]
        for i in 0..<order.int(data, directory, 2) {
            let at = directory + 2 + i * Self.entrySize
            guard at + Self.entrySize <= data.count else { throw GeoTIFFTrouble.truncated }
            let count = order.int(data, at + 4, 4)
            guard let tag = TIFFTag(rawValue: order.int(data, at, 2)), values[tag] == nil else { continue }
            guard let type = TIFFFieldType(rawValue: order.int(data, at + 2, 2)), type.isRead(as: tag),
                (1...Self.mostNumbers).contains(count)
            else { throw GeoTIFFTrouble.unsupported("tag \(tag.rawValue) has an unreadable value") }
            let length = type.size * count
            // A value of up to 4 bytes sits in the entry itself.
            let value = length > 4 ? order.int(data, at + 8, 4) : at + 8
            guard value + length <= data.count else { throw GeoTIFFTrouble.truncated }
            if type == .text {
                let start = data.startIndex + value, text = data[start..<(start + length)].prefix { $0 != 0 }
                texts[tag] = String(decoding: text, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            }
            values[tag] = (0..<count).compactMap { order.number(data, value + $0 * type.size, type: type) }
        }
        self.values = values
        self.texts = texts
    }

    func holds(_ tag: TIFFTag) -> Bool {
        !numbers(tag).isEmpty
    }

    func numbers(_ tag: TIFFTag) -> [Double] {
        values[tag] ?? []
    }

    func text(_ tag: TIFFTag) -> String? { texts[tag] }

    /// The first number. Nil without the tag.
    func whole(_ tag: TIFFTag) throws -> Int? {
        guard let first = numbers(tag).first else { return nil }
        guard let whole = Self.whole(first) else {
            throw GeoTIFFTrouble.unsupported("tag \(tag.rawValue) has an unreadable value")
        }
        return whole
    }

    /// Nil in place of a number that is not whole.
    func wholes(_ tag: TIFFTag) -> [Int?] {
        numbers(tag).map(Self.whole)
    }

    private static func whole(_ value: Double) -> Int? {
        (0..<1e15).contains(value) ? Int(exactly: value) : nil
    }
}
