struct VersionCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        CLILog.line(Version.full)
        CLIOutput.result(["version": .string(Version.full)])
        return 0
    }
}
