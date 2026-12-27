import Foundation

/// mkgmap takes the first tag there is, readable or not.
enum ReadableText {
    /// Of a name, after the tags of the map.
    static let lastNameKeys = ["int_name", "name:en"]

    /// Symbols do not count: a text is not given up for a currency sign.
    static func reads(_ text: String, codePage: Int) -> Bool {
        isPlain(text, codePage: codePage) || readsLetterByLetter(text, codePage: codePage)
    }

    /// `reads` without the quick look at the bytes.
    static func readsLetterByLetter(_ text: String, codePage: Int) -> Bool {
        guard let unreadable = MkgmapUnreadable.pages[codePage] else { return true }
        // As mkgmap composes them.
        return text.precomposedStringWithCanonicalMapping.unicodeScalars.allSatisfy { scalar in
            !isLetterOrMark(scalar) || (scalar.value <= 0xFFFF && !isListed(UInt16(scalar.value), in: unreadable))
        }
    }

    /// The place of the text for mkgmap, and the first readable one for it. A text emptied by the
    /// cleaning gives way too.
    /// - Parameters:
    ///   - order: the tags that mkgmap looks at.
    ///   - others: the tags looked at after them here.
    static func replacement(
        in tags: [(String, String)],
        order: [String],
        others: [String] = [],
        codePage: Int
    ) -> (at: Int, value: String)? {
        // mkgmap has no empty tags.
        func place(of key: String) -> Int? { tags.firstIndex { $0.0 == key && !$0.1.isEmpty } }
        let named = order.firstResult(place)
        guard let at = named ?? tags.firstIndex(where: { order.contains($0.0) }),
            tags[at].1.isEmpty || !reads(tags[at].1, codePage: codePage)
        else { return nil }
        for key in order + others {
            if let other = place(of: key), reads(tags[other].1, codePage: codePage) { return (at, tags[other].1) }
        }
        return nil
    }

    static func choose(
        in tags: inout [(String, String)],
        order: [String],
        others: [String] = [],
        codePage: Int
    )
        -> Bool
    {
        guard let found = replacement(in: tags, order: order, others: others, codePage: codePage) else { return false }
        tags[found.at].1 = found.value
        return true
    }

    /// Whether the bytes alone show a readable text, as for nearly all the names.
    private static func isPlain(_ text: String, codePage: Int) -> Bool {
        let isCyrillic = codePage == CodePage.cyrillic
        var utf8 = text.utf8.makeIterator()
        while let byte = utf8.next() {
            switch byte {
            case 0x00...0x7F: continue
            // U+0080 to U+017F: Latin. U+0400 to U+047F: Cyrillic.
            case 0xC2...0xC5: _ = utf8.next()
            case 0xD0...0xD1 where isCyrillic: _ = utf8.next()
            // U+2000 to U+203F: dashes and quotes.
            case 0xE2:
                guard utf8.next() == 0x80 else { return false }
                _ = utf8.next()
            default: return false
            }
        }
        return true
    }

    private static func isLetterOrMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return scalar.properties.isAlphabetic
        }
    }

    private static func isListed(_ value: UInt16, in ranges: [ClosedRange<UInt16>]) -> Bool {
        var low = 0
        var high = ranges.count
        while low < high {
            let middle = (low + high) / 2
            if ranges[middle].upperBound < value { low = middle + 1 } else { high = middle }
        }
        return low < ranges.count && ranges[low].contains(value)
    }
}
