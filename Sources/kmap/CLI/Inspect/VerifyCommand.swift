import Foundation

/// `kmap verify`. Without a path, every map in the output folder.
struct VerifyCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { CLIFlags(arguments).positionals.isEmpty }

    func run() -> Int32 {
        let flags = CLIFlags(arguments)
        if let refused = flags.refusal("verify") { return refused }
        let paths = flags.positionals
        let checked = paths.isEmpty ? builtMaps(in: SettingsStore().settings.outputURL) : paths
        guard !checked.isEmpty else {
            CLILog.line("no maps to check — pass a .img path, or build one first")
            CLIOutput.result(["maps": .array([])])
            return 0
        }

        var failed = false
        var reported: [JSONValue] = []
        for path in checked {
            let report = MapVerifier.verify(PathText.expand(path))
            reported.append(VerifyListing(report: report).give())
            if report.failed { failed = true }
        }
        CLIOutput.result(["maps": .array(reported)])
        return failed ? CLIExit.failed : 0
    }

    /// The map of a build is in a sub-folder.
    private func builtMaps(in root: URL) -> [String] {
        var found = FolderListing.contents(of: root, extension: "img").map(\.path)
        for entry in FolderListing.contents(of: root) where FileTools.isDirectory(entry) {
            found.append(contentsOf: FolderListing.contents(of: entry, extension: "img").map(\.path))
        }
        return found
    }
}
