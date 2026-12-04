import Foundation

enum RuleReassignmentError: LocalizedError {
    case alreadyMoved(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .alreadyMoved(let line):
            return t("that rule has already been reassigned: %@", truncate(line, to: 60))
        case .failed(let why): return why
        }
    }
}
