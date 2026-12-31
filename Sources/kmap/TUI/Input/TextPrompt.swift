import Foundation

struct TextPrompt {
    var text = ""

    enum Outcome {
        case typing
        /// By Enter, without the spaces at the ends.
        case accepted(String)
        case cancelled
        case quit
    }

    mutating func handle(_ key: KeyEvent) -> Outcome {
        switch key {
        case .esc:
            text = ""
            return .cancelled
        case .enter:
            let wanted = text.trimmingCharacters(in: .whitespaces)
            text = ""
            return .accepted(wanted)
        case .ctrl("c"):
            return .quit
        default:
            _ = text.type(key)
            return .typing
        }
    }
}
