import Foundation

/// What receivers expect a code to stand for.
enum GarminStandard {
    /// Settlements, which a receiver draws itself and no TYP paints.
    static let cityTypes: Set<Int> = Set((0x01...0x11).map { $0 << 8 })

    private static let table: [String: (ru: String, en: String)] = {
        var out: [String: (ru: String, en: String)] = [:]
        for line in StyleAssets.garminTypes.split(whereSeparator: \.isNewline) {
            guard !line.hasPrefix("#") else { continue }
            let fields = line.split(separator: "|")
            guard fields.count == 4 else { continue }
            out["\(fields[0])\(fields[1])"] = (String(fields[2]), String(fields[3]))
        }
        return out
    }()

    /// The plain numbers Garmin routes on: only a rule meant to be routable may emit one.
    static func routable(_ type: Int) -> Bool { type >= 0x01 && type <= 0x16 }

    /// A point by its subtype first, then by its type.
    static func meaning(_ kind: MapElementKind, _ code: Int, russian: Bool) -> String? {
        if kind == .point {
            let exactKey = "P\(String(format: "%04x", code > 0xFF ? code : code << 8))"
            if let found = table[exactKey] { return russian ? found.ru : found.en }
            let family = "P\(String(format: "%02x", code > 0xFF ? code >> 8 : code))"
            guard let found = table[family] else { return nil }
            return russian ? found.ru : found.en
        }
        let key = "\(letter(kind))\(String(format: "%02x", code))"
        guard let found = table[key] else { return nil }
        return russian ? found.ru : found.en
    }

    /// Not by the type of a point alone: "Food & drink" is no name for 1 dish.
    static func exactMeaning(
        _ kind: MapElementKind,
        _ code: Int,
        russian: Bool
    ) -> String? {
        if kind == .point {
            let key = "P\(String(format: "%04x", code > 0xFF ? code : code << 8))"
            guard let found = table[key] else { return nil }
            return russian ? found.ru : found.en
        }
        return meaning(kind, code, russian: russian)
    }

    private static func letter(_ kind: MapElementKind) -> String {
        switch kind {
        case .point: return "P"
        case .line: return "L"
        case .polygon: return "A"
        }
    }
}
