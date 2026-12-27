import Foundation

/// Reads the statements of a rule file down to `<finalize>`, with those of the includes in their
/// place.
struct StyleStatementReader {
    private static let deepest = 4

    private let root: URL
    private let depth: Int
    private var rest: Substring
    private var statements: [StyleStatement] = []

    private init(_ text: String, root: URL, depth: Int) {
        self.root = root
        self.depth = depth
        rest = text[...]
    }

    static func statements(of file: String, in root: URL) -> [StyleStatement] {
        read(file, in: root, depth: 0)
    }

    private static func read(_ file: String, in root: URL, depth: Int) -> [StyleStatement] {
        guard depth < deepest, let text = try? String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
        else { return [] }
        var reader = StyleStatementReader(text, root: root, depth: depth)
        reader.readAll()
        return reader.statements
    }

    private mutating func readAll() {
        while true {
            skipBlanks()
            guard !rest.isEmpty, !rest.hasPrefix("<finalize>") else { return }
            if rest.hasPrefix("include ") {
                let file = take { $0 == ";" || $0.isNewline }.dropFirst("include ".count)
                rest = rest.dropFirst()
                let name = file.trimmingCharacters(in: CharacterSet(charactersIn: " '\""))
                statements += Self.read(name, in: root, depth: depth + 1)
                continue
            }
            let before = rest.startIndex
            readStatement()
            // Not a statement: past the sign that ends nothing.
            if rest.startIndex == before { rest = rest.dropFirst() }
        }
    }

    private mutating func readStatement() {
        let condition = take { $0 == "{" || $0 == "[" }
        var actions: [TagAction] = [], code: Int?, tail = ""
        if rest.first == "{" {
            rest = rest.dropFirst()
            actions = TagAction.read(take { $0 == "}" })
            rest = rest.dropFirst()
            skipBlanks()
        }
        if rest.first == "[" {
            rest = rest.dropFirst()
            let type = take { $0 == "]" }.trimmingCharacters(in: .whitespaces)
            rest = rest.dropFirst()
            let digits = type.lowercased().hasPrefix("0x") ? type.dropFirst(2).prefix(while: \.isHexDigit) : ""
            code = Int(digits, radix: 16)
            tail = String(type.dropFirst(2 + digits.count))
        }
        guard !condition.isEmpty else { return }
        statements.append(StyleStatement(condition: condition, actions: actions, code: code, tail: tail))
    }

    /// Down to a sign outside quotes, comments and `${...}`, which stays.
    private mutating func take(until isEnd: (Character) -> Bool) -> String {
        var out = "", quote: Character?, isReference = false
        while let sign = rest.first {
            if let open = quote {
                if sign == open { quote = nil }
            } else if isReference {
                if sign == "}" { isReference = false }
            } else if sign == "'" || sign == "\"" {
                quote = sign
            } else if sign == "{", out.last == "$" {
                isReference = true
            } else if isEnd(sign) {
                break
            } else if sign == "#" {
                rest = rest.drop { !$0.isNewline }
                continue
            }
            out.append(sign.isNewline ? " " : sign)
            rest = rest.dropFirst()
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    private mutating func skipBlanks() {
        while let sign = rest.first, sign.isWhitespace || sign == "#" {
            rest = sign == "#" ? rest.drop { !$0.isNewline } : rest.dropFirst()
        }
    }
}
