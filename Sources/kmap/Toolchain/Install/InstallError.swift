import Foundation

struct InstallError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) { errorDescription = message }
}
