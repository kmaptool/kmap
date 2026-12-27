import Foundation

/// Headless entry point. Not translated: scripts match on flags and messages.
enum CLI {
    static let commands: [String: any CLICommand.Type] = [
        "-h": HelpCommand.self,
        "--help": HelpCommand.self,
        "help": HelpCommand.self,
        "-v": VersionCommand.self,
        "--version": VersionCommand.self,
        "version": VersionCommand.self,
        "doctor": DoctorCommand.self,
        "install": InstallCommand.self,
        "regions": RegionsCommand.self,
        "build": BuildCommand.self,
        "styles": StylesCommand.self,
        "profiles": ProfilesCommand.self,
        "hideable": HideableCommand.self,
        "verify": VerifyCommand.self,
        "coverage": CoverageCommand.self,
        "typinfo": TypinfoCommand.self,
        "typdump": TypdumpCommand.self,
        "typgen": TypgenCommand.self,
        "extract-typ": ExtractTypCommand.self,
        "recover": RecoverCommand.self,
        "recover-check": RecoverCheckCommand.self,
        "img-elements": ImgElementsCommand.self,
        "split": SplitCommand.self,
        "contours": ContoursCommand.self,
        "repair-roads": RepairRoadsCommand.self,
        "burn-peaks": BurnPeaksCommand.self,
        "make-gpi": MakeGPICommand.self,
        "osm-scan": OSMScanCommand.self,
        "fetch-dem": FetchDEMCommand.self,
        "dem-cost": DEMCostCommand.self,
        "tif": TifCommand.self,
        "tif2hgt": Tif2hgtCommand.self,
        "embed-assets": EmbedAssetsCommand.self
    ]

    static func run(_ arguments: [String]) async -> Int32 {
        let (rest, options) = CLIOptions.take(from: arguments)
        let name = rest.first ?? "help"
        CLIOutput.begin(options, command: name)
        let console = ConsoleCodePage.utf8()
        defer { console.restore() }
        return CLIOutput.end(await answer(name, Array(rest.dropFirst())))
    }

    private static func answer(_ name: String, _ arguments: [String]) async -> Int32 {
        // `install` has a help of its own.
        if name != "install", HelpCommand.isAsked(in: arguments) {
            return HelpCommand(arguments: []).run()
        }
        guard let command = commands[name]?.init(arguments: arguments) else {
            let code = CLIOutput.failure("unknown command: \(name)", code: CLIExit.refused)
            CLILog.line("")
            CLILog.line(UsageText.whole)
            return code
        }
        if command.readsSettings, let why = CLISettings.check() { return CLIOutput.failure(why) }
        return await command.run()
    }
}
