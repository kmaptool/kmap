import Foundation

/// `kmap install [tool]`. Without a tool, everything missing for a build.
struct InstallCommand: CLICommand {
    let arguments: [String]

    func run() async -> Int32 {
        if HelpCommand.isAsked(in: arguments) {
            CLILog.line(InstallHelp.text)
            CLIOutput.result(["usage": .string(InstallHelp.text)])
            return 0
        }
        let downloading = arguments.contains("--download")
        let names = arguments.filter { !$0.hasPrefix("-") }
        if let refusal = refusal(of: names, downloading: downloading) {
            return CLIOutput.refuse(refusal + " — try: kmap install --help")
        }
        let requested = names.first
        let toolchain = Toolchain(settings: CLISettings.store())
        let status = toolchain.status()
        let plan = { @Sendable status in
            InstallPlan.tools(status, requested: requested, downloading: downloading)
        }
        guard !plan(status).isEmpty else { return InstallPlan.nothingToDo(status, requested: requested) }
        let installs = ToolInstalls(plan: { plan(toolchain.status()) }) { id, log, runner in
            try await toolchain.install(id, log: log, runner: runner, downloading: downloading)
        }
        return await Interrupts.cancelling {
            if let code = await installs.run() { return code }
            CLILog.line("")
            // A tool named and installed is a success, whatever else is missing.
            let ready = DoctorCommand(arguments: []).run()
            return requested == nil ? ready : 0
        }
    }

    private func refusal(of names: [String], downloading: Bool) -> String? {
        if let flag = arguments.first(where: { $0.hasPrefix("-") && $0 != "--download" }) {
            return "unknown option for kmap install: \(flag)"
        }
        if downloading, names != ["java"] {
            return "--download is used only with java"
        }
        if names.count > 1 { return "kmap install installs 1 tool at a time, \(names.count) given" }
        if let name = names.first, !Toolchain.installableIDs.contains(name) {
            return "tool not found: \(name)"
        }
        return nil
    }
}
