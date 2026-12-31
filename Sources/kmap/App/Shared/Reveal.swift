import Foundation

/// Does nothing without a file manager.
enum Reveal {
    /// False without a file manager, or if it did not start.
    @discardableResult
    static func show(_ url: URL) -> Bool {
        guard let command = FileReveal.command(for: url) else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.arguments
        // Not the terminal: a file manager reading it would take the keys.
        process.standardInput = ChildStreams.empty
        process.standardOutput = ChildStreams.discarded
        process.standardError = ChildStreams.discarded
        return (try? process.run()) != nil
    }
}
