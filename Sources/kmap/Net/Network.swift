import Foundation

/// Whether this process may use the network. A test run may not: screens start requests in the
/// background, and on Linux one still running at the exit crashes the process.
enum Network {
    static let isOpen = !TestRun.isOn

    /// Called before every connection. A test server on this machine is allowed in a test run.
    static func ensureOpen(_ url: URL? = nil) throws {
        guard isOpen || url.map(isLoopback) == true else { throw NetworkClosed() }
    }

    static func isLoopback(_ url: URL) -> Bool { ["127.0.0.1", "localhost", "::1"].contains(url.host ?? "") }
}
