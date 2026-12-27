/// A statement of a rule file: a condition with actions, a type, or both.
struct StyleStatement {
    let condition: String
    let actions: [TagAction]
    let code: Int?
    /// What follows the code inside the brackets.
    let tail: String

    /// Whether the statements below are read for the object too.
    var goesOn: Bool { code == nil || words.contains("continue") }

    /// Whether they see what the actions did: `continue` alone draws a copy.
    var keepsActions: Bool { code == nil || words.contains("with_actions") }

    var isRoad: Bool { words.contains { $0.hasPrefix("road_class=") } }

    private var words: [Substring] { tail.split(separator: " ") }
}
