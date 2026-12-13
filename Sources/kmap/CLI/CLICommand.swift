protocol CLICommand: Sendable {
    init(arguments: [String])

    func run() async -> Int32
}
