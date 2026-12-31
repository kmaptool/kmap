import Foundation

/// A typed colour of a picture: `#RRGGBB`, or the word for no colour.
enum TypedColour {
    case clear
    case hex(String)

    init?(_ text: String) {
        guard let colour = try? TypColourEdit.normalized(ColourWord.isNone(text) ? nil : text) else { return nil }
        self = colour == "none" ? .clear : .hex(colour)
    }

    var value: String? {
        switch self {
        case .clear: nil
        case .hex(let colour): colour
        }
    }
}
