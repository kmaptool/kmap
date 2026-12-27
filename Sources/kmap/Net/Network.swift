import Foundation

/// Whether this process may reach the network. A test run may not: screens start requests in the
/// background, and on Linux one still running at the exit crashes the process.
enum Network {
    static let isOpen = !Paths.isATestRun

    /// What a fetch in a test run throws. Not a URLError: nothing retries it, so a test
    /// that reaches for the network fails at once instead of sleeping through backoff.
    struct Closed: LocalizedError {
        var errorDescription: String? { "no network in a test run" }
    }

    /// Called first by everything that opens a connection. A test's own server on this
    /// machine is reached in a test run too.
    static func ensureOpen(_ url: URL? = nil) throws {
        guard isOpen || url.map(isLoopback) == true else { throw Closed() }
    }

    static func isLoopback(_ url: URL) -> Bool {
        ["127.0.0.1", "localhost", "::1"].contains(url.host ?? "")
    }
}
