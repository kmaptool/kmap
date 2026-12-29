import Foundation

/// For a request in a test run. Not a URLError, which would be retried after a pause.
struct NetworkClosed: LocalizedError {
    var errorDescription: String? { "no network in a test run" }
}
