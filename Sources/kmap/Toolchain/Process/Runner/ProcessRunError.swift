import Foundation

enum ProcessRunError: Error, LocalizedError {
    case launchFailed(String)
    case failed(command: String, exitCode: Int32, tail: [String])
    case cancelled

    private static let reportedTail = 6

    var errorDescription: String? {
        switch self {
        case .launchFailed(let m): return t("could not launch: %@", m)
        case .cancelled: return t("cancelled")
        case .failed(let command, let code, let tail):
            let detail = tail.suffix(Self.reportedTail).joined(separator: "\n  ")
            return t("%1$@ exited with code %2$d", command, code)
                + (detail.isEmpty ? "" : "\n  \(detail)")
        }
    }
}
