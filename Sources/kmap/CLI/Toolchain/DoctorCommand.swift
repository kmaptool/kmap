/// `kmap doctor`. Exits 1 while a required tool is missing.
struct DoctorCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        if let extra = arguments.first { return CLIOutput.refuse("unexpected argument for kmap doctor: \(extra)") }
        let store = CLISettings.store()
        return DoctorAnswer(tools: Toolchain(settings: store).status(), settings: store.settings).give()
    }
}
