import Foundation

/// A term of a plain condition: `k=v`, `k=*`, `k!=v`, `k!=*`, or a comparison by the first number
/// in the value. A term kmap cannot judge keeps its place: the terms before it decide first.
enum DefaultRuleTerm {
    case equals(key: String, value: String)
    case differs(key: String, value: String)
    case compares(key: String, op: String, limit: Double)
    case unknown

    init(_ term: String) {
        for op in ["!=", ">=", "<=", "=", ">", "<"] {
            guard let at = term.range(of: op) else { continue }
            let key = term[..<at.lowerBound].trimmingCharacters(in: .whitespaces)
            var value = term[at.upperBound...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, "'\"".contains(first), value.last == first {
                value = String(value.dropFirst().dropLast())
            }
            guard !key.isEmpty, !key.hasPrefix("mkgmap:") else {
                self = .unknown
                return
            }
            switch op {
            case "=": self = .equals(key: key, value: value)
            case "!=": self = .differs(key: key, value: value)
            default:
                guard let limit = Double(value) else {
                    self = .unknown
                    return
                }
                self = .compares(key: key, op: op, limit: limit)
            }
            return
        }
        self = .unknown
    }

    /// Whether the tags meet the term; nil where it cannot be judged. A value with no
    /// number fails a comparison, as in mkgmap.
    func holds(for tags: [String: String]) -> Bool? {
        switch self {
        case .equals(let key, let value): return value == "*" ? tags[key] != nil : tags[key] == value
        case .differs(let key, let value): return value == "*" ? tags[key] == nil : tags[key] != value
        case .compares(let key, let op, let limit):
            guard let number = tags[key].flatMap(Self.leadingNumber) else { return false }
            switch op {
            case ">": return number > limit
            case ">=": return number >= limit
            case "<": return number < limit
            default: return number <= limit
            }
        case .unknown: return nil
        }
    }

    /// The first number in a value, as mkgmap finds it: `75000 (2010)` and `~75000` are 75000; `c.
    /// 75000` is none.
    private static func leadingNumber(_ value: String) -> Double? {
        let chars = Array(value)
        func part(_ c: Character) -> Bool { c.isASCII && (c.isNumber || c == ".") }
        guard
            var at = chars.indices.first(where: {
                part(chars[$0]) || (chars[$0] == "-" && $0 + 1 < chars.count && part(chars[$0 + 1]))
            })
        else { return nil }
        let from = at
        if chars[at] == "-" { at += 1 }
        while at < chars.count, part(chars[at]) { at += 1 }
        return Double(String(chars[from..<at]))
    }
}
