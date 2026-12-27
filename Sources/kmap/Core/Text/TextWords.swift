import Foundation

/// The words of a text, to compare it with another whatever the case and the punctuation.
struct TextWords: Equatable {
    private(set) var words: [String]

    init(_ text: String) { words = text.lowercased().split { !($0.isLetter || $0.isNumber) }.map(String.init) }

    var isEmpty: Bool { words.isEmpty }

    static func + (one: Self, other: Self) -> Self {
        var both = one
        both.words += other.words
        return both
    }

    /// Whole words in a row: "Spring" of "Holy Spring", not "closed" of "Closedown Beach".
    func isPart(of other: Self) -> Bool {
        let whole = other.words
        return whole.count >= words.count
            && (0...(whole.count - words.count)).contains {
                whole[$0..<($0 + words.count)].elementsEqual(words)
            }
    }
}
