protocol CLICommand: Sendable {
    /// Whether it needs the settings file, and so does not run where that cannot be opened.
    var readsSettings: Bool { get }

    init(arguments: [String])

    func run() async -> Int32
}

extension CLICommand {
    var readsSettings: Bool { false }
}
