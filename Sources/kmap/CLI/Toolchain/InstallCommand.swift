import Foundation

struct InstallCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { !HelpCommand.isAsked(in: arguments) }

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
        let requested = names.first.flatMap(ToolID.init)
        // Watched before the first look at the tools, which starts Java.
        return await Interrupts.cancelling {
            let toolchain = Toolchain(settings: SettingsStore())
            let status = toolchain.status()
            // The check of the tools runs to its end.
            if Task.isCancelled { return CLIOutput.cancelled() }
            let plan = { @Sendable status in
                InstallPlan.tools(status, requested: requested, downloading: downloading)
            }
            guard !plan(status).isEmpty else { return InstallPlan.nothingToDo(status, requested: requested) }
            let installs = InstallSequence(plan: { plan(toolchain.status()) }) { id, log, runner in
                try await ToolInstall(toolchain: toolchain, log: log, runner: runner).run(id, downloading: downloading)
            }
            if let code = await installs.run() { return code }
            CLILog.line("")
            let ready = DoctorCommand(arguments: []).run()
            return requested == nil ? ready : 0
        }
    }

    private func refusal(of names: [String], downloading: Bool) -> String? {
        if let flag = arguments.first(where: { $0.hasPrefix("-") && $0 != "--download" }) {
            return "unknown option for kmap install: \(flag)"
        }
        if downloading, names != [ToolID.java.rawValue] {
            return "--download is used only with java"
        }
        if names.count > 1 { return "kmap install installs 1 tool at a time, \(names.count) given" }
        if let name = names.first, ToolID(rawValue: name) == nil {
            return "tool not found: \(name)"
        }
        return nil
    }
}
