import Foundation

struct DoctorAnswer {
    let tools: [ToolStatus]
    let settings: Settings

    func give() -> Int32 {
        // The names are translated, so no fixed width fits.
        let column = tools.map(\.name.count).max() ?? 0
        for tool in tools {
            let mark = tool.isReady ? "ok     " : "MISSING"
            let said = [tool.version, tool.note].compactMap { $0 }.joined(separator: "  ")
            CLILog.line("\(mark)  \(tool.name.padded(to: column))  \(said)")
            if let path = tool.path { CLILog.line("         \(path)") }
        }
        CLILog.line("")
        CLILog.line("output  \(Paths.display(settings.outputURL))")
        CLILog.line("work    \(Paths.display(settings.workURL))")
        CLILog.line("cache   \(Paths.display(Paths.pbfCache))")
        CLILog.line("")
        CLILog.line("vector code  \(VectorCode.name)")
        let allReady = tools.allSatisfy { $0.isReady || $0.isOptional }
        CLIOutput.result([
            "ready": .bool(allReady),
            "tools": .array(
                tools.map { tool in
                    [
                        "id": .string(tool.id), "name": .string(tool.name),
                        "ready": .bool(tool.isReady), "installable": .bool(tool.installable),
                        "optional": .bool(tool.isOptional),
                        "version": .of(tool.version), "note": .of(tool.note),
                        "path": .of(tool.path)
                    ]
                }
            ),
            "folders": [
                "output": .string(settings.outputURL.path),
                "work": .string(settings.workURL.path),
                "cache": .string(Paths.pbfCache.path)
            ],
            "vectorCode": .string(VectorCode.name)
        ])
        return allReady ? 0 : CLIExit.failed
    }
}
