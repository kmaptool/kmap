import Foundation

struct TypeRule: Equatable {
    let condition: String
    /// What follows the code inside the brackets, such as `resolution 24 continue`.
    let tail: String
    /// Verbatim, as a reassignment replaces exactly this text.
    let raw: String
    /// The number of its first line in its file, from 0.
    let line: Int

    /// The number of its last line.
    var end: Int { line + raw.count { $0 == "\n" } }

    /// Whether the rules below read the object too.
    var goesOn: Bool { words.contains("continue") }

    /// Whether the next rules see the object as it was before the actions of this one.
    var changesACopy: Bool { goesOn && !words.contains("with_actions") }

    private var words: [Substring] { tail.split(separator: " ") }
}
