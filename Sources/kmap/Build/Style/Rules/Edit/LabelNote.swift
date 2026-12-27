import Foundation

/// Rules that add a note to a label: "Old Oak (gazebo)".
struct LabelNote {
    let note: String
    /// For a place without a name.
    let alone: String
    /// The start of the word in a name that has it already, where it is not the note itself.
    var stem: String?

    /// The rule for a name with the note has no type, as a rule below it draws the place: a sheet of
    /// a recovered style retypes each rule that draws.
    /// - Parameter type: in brackets, or empty where none of them draws.
    func rules(for condition: String, type: String = "") -> String {
        let end = type.isEmpty ? "" : " \(type)"
        return """
            \(condition) & \(JavaPattern.nameSaying(stem ?? note)) { name '${name}' }
            \(condition) & name=* { name '${name} (\(note))' }\(end)
            \(condition) & name!=* { name '\(alone)' }\(end)
            """
    }
}
