import Foundation

enum WordList {
    static func rows(of text: String) -> [(key: String, value: String)] {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let bar = line.firstIndex(of: "|") else { return nil }
            return (String(line[..<bar]), String(line[line.index(after: bar)...]))
        }
    }
}
