struct HelpCommand: CLICommand {
    let arguments: [String]

    static func isAsked(in arguments: [String]) -> Bool {
        arguments.contains { $0 == "--help" || $0 == "-h" }
    }

    func run() -> Int32 {
        CLILog.line(UsageText.whole)
        CLIOutput.result(["usage": .string(UsageText.whole)])
        return 0
    }
}
