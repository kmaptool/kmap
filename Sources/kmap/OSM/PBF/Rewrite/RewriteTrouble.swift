import Foundation

enum RewriteTrouble: Error, CustomStringConvertible, LocalizedError {
    case writesOverItsInput(String)

    var description: String {
        switch self {
        case .writesOverItsInput(let path):
            "\(path) is read while it is written: name another file for the output"
        }
    }

    /// Windows does not move a file that is being read.
    static func refuseOverwriting(_ source: URL, _ others: [URL], with destination: URL) throws {
        if ([source] + others).contains(where: destination.sameFile) {
            throw RewriteTrouble.writesOverItsInput(destination.nativePath)
        }
    }
}
