import Foundation

struct InstallFailed: Error, LocalizedError {
    var errorDescription: String? { "did not work" }
}
