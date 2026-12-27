/// Exits with 1 while a required tool is missing.
struct DoctorCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { true }

    func run() -> Int32 {
        if let extra = arguments.first { return CLIOutput.refuse("unexpected argument for kmap doctor: \(extra)") }
        let store = SettingsStore()
        return DoctorAnswer(tools: Toolchain(settings: store).status(), settings: store.settings).give()
    }
}
