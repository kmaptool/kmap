import Foundation

/// The prose of the command line. Scripts compare it byte for byte.
enum CLILog {
    typealias Sink = @Sendable (_ text: String, _ isError: Bool) -> Void

    private static let destination = Locked<Sink?>(nil)
    private static let silence = Locked(false)

    /// Receives the output instead of the standard streams.
    static var sink: Sink? {
        get { destination.withLock { $0 } }
        set { destination.withLock { $0 = newValue } }
    }

    static var proseSuppressed: Bool {
        get { silence.withLock { $0 } }
        set { silence.withLock { $0 = newValue } }
    }

    static func line(_ text: String = "") { write(text + "\n") }

    static func write(_ text: String) {
        guard !proseSuppressed else { return }
        emit(text, isError: false)
    }

    static func error(_ text: String) {
        guard !proseSuppressed else { return }
        emit(text + "\n", isError: true)
    }

    /// A line of the event stream, never suppressed.
    static func data(_ text: String) { emit(text + "\n", isError: false) }

    private static func emit(_ text: String, isError: Bool) {
        if let sink {
            sink(text, isError)
            return
        }
        let handle = isError ? FileHandle.standardError : FileHandle.standardOutput
        // A closed pipe or a full disk does not end the run.
        try? handle.write(contentsOf: Data(text.utf8))
    }
}
