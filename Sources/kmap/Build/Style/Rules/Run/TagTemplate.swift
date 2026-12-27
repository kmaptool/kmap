import Foundation

/// A value as an action writes it: `'${ref} (${name|def:none})'`.
struct TagTemplate {
    private enum Part {
        case text(String)
        case tag(key: String, fallback: String?)
    }

    private let parts: [Part]

    init(_ written: String) {
        var text = written[...]
        if text.count >= 2, let quote = text.first, "'\"".contains(quote), text.last == quote {
            text = text.dropFirst().dropLast()
        }
        var parts: [Part] = []
        while let found = text.firstMatch(of: #/\$\{([^}]*)\}|\$\(([^)]*)\)/#) {
            parts.append(.text(String(text[..<found.range.lowerBound])))
            let names = (found.output.1 ?? found.output.2 ?? "").split(separator: "|")
            let fallback = names.dropFirst().first { $0.hasPrefix("def:") }?.dropFirst("def:".count)
            parts.append(.tag(key: String(names.first ?? ""), fallback: fallback.map(String.init)))
            text = text[found.range.upperBound...]
        }
        self.parts = parts + [.text(String(text))]
    }

    var keys: [String] {
        parts.compactMap { part in
            if case .tag(let key, _) = part { return key }
            return nil
        }
    }

    /// Nil where a tag it names is not there. The other filters change only how a value is written.
    func value(for tags: [String: String]) -> String? {
        var out = ""
        for part in parts {
            switch part {
            case .text(let text): out += text
            case .tag(let key, let fallback):
                guard let value = tags[key] ?? fallback else { return nil }
                out += value
            }
        }
        return out
    }
}
