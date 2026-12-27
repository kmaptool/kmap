import Foundation

/// A term of a condition: `k=v`, `k=*`, `k!=v`, `k!=*`, `k ~ 'pattern'`, or a comparison by the first
/// number in the value.
enum DefaultRuleTerm {
    case equals(key: String, value: String)
    case differs(key: String, value: String)
    case compares(key: String, op: String, limit: Double)
    case matches(key: String, pattern: NSRegularExpression)
    case unknown

    init(_ term: String) {
        // The first sign is the operator: a pattern may hold the others.
        let sign = term.firstIndex { "~!=<>".contains($0) } ?? term.endIndex
        for op in ["~", "!=", ">=", "<=", "=", ">", "<"] {
            guard let at = term.range(of: op, options: .anchored, range: sign..<term.endIndex) else { continue }
            let key = term[..<at.lowerBound].trimmingCharacters(in: .whitespaces)
            var value = term[at.upperBound...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, "'\"".contains(first), value.last == first {
                value = String(value.dropFirst().dropLast())
            }
            guard !key.isEmpty else {
                self = .unknown
                return
            }
            switch op {
            case "~":
                guard let pattern = JavaPattern.whole(value) else {
                    self = .unknown
                    return
                }
                self = .matches(key: key, pattern: pattern)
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

    /// The tag without which the term does not hold.
    var asked: (key: String, value: String?)? {
        switch self {
        case .equals(let key, let value): return key.hasSuffix("()") ? nil : (key, value == "*" ? nil : value)
        case .compares(let key, _, _), .matches(let key, _): return key.hasSuffix("()") ? nil : (key, nil)
        case .differs, .unknown: return nil
        }
    }

    /// The key, and whether the term is of its value or only of the presence of the tag.
    var compared: (key: String, isCompared: Bool)? {
        switch self {
        case .equals(let key, let value), .differs(let key, let value): return (key, value != "*")
        case .compares(let key, _, _), .matches(let key, _): return (key, true)
        case .unknown: return nil
        }
    }

    private var key: String? {
        switch self {
        case .equals(let key, _), .differs(let key, _), .compares(let key, _, _), .matches(let key, _): return key
        case .unknown: return nil
        }
    }

    /// Whether the tags meet the term; nil where it cannot be judged. A value with no
    /// number fails a comparison, as in mkgmap.
    /// - Parameter tags: of the object, with the answer of a function, `area_size()`, where known.
    func holds(for tags: [String: String], absent: AbsentTags = AbsentTags()) -> Bool? {
        if let key, tags[key] == nil, absent.mayBeThere(key) { return nil }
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
        case .matches(let key, let pattern):
            guard let value = tags[key] else { return false }
            return pattern.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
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
