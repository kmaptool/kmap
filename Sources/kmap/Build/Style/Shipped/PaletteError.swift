import Foundation

enum PaletteError: LocalizedError {
    case badLine(Int, text: String, why: String)

    var errorDescription: String? {
        switch self {
        case .badLine(let number, let text, let why): return "palette line \(number): \(why) — \(text)"
        }
    }
}
