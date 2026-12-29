import Foundation

enum TypReadError: LocalizedError {
    case notATyp
    case truncated

    var errorDescription: String? {
        switch self {
        case .notATyp: return t("not a TYP file — the GARMIN TYP signature is missing")
        case .truncated: return t("the TYP is cut short")
        }
    }
}
