import Foundation

struct ExtractTypCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["out"], switches: ["force"])
        if let refused = flags.refusal("extract-typ") { return refused }
        let paths = flags.positionals
        guard !paths.isEmpty else {
            return CLIOutput.refuse("usage: kmap extract-typ <map.img>… [--out=DIR] [--force]")
        }
        guard !CLIOutput.isJSON else {
            return CLIOutput.refuse(
                "extract-typ requires an interactive copyright confirmation, which is not available"
                    + " with --json — run it without --json"
            )
        }
        if let absent = paths.first(where: { !FileTools.exists(Paths.expand($0)) }) {
            return CLIOutput.failure("file not found: \(absent)")
        }
        let library = Paths.root.appendingPathComponent("typ", isDirectory: true)
        let folder = flags.value("out").map(Paths.expand) ?? library
        guard !FileTools.exists(folder) || FileTools.isDirectory(folder) else { return notAFolder(folder) }
        guard CopyrightQuestion(paths: paths).isConfirmed() else {
            CLILog.line("nothing was imported")
            return CLIExit.failed
        }
        Paths.ensure(folder)
        guard FileTools.isDirectory(folder) else { return notAFolder(folder) }
        var failed = false
        var written: Set<URL> = []
        for url in paths.map(Paths.expand) {
            if let why = extract(url, into: folder, force: flags.has("force"), written: &written) {
                CLILog.error("\(url.lastPathComponent): \(why)")
                failed = true
            }
        }
        guard !failed else { return CLIExit.failed }
        guard folder.sameFile(as: library) else { return 0 }
        CLILog.line("\nBuild with it — every .typ under \(Paths.display(library)) is available as a style,")
        CLILog.line("and an existing one is overwritten only with --force.")
        return 0
    }

    /// Returns the reason of a failure.
    func extract(_ url: URL, into folder: URL, force: Bool, written: inout Set<URL>) -> String? {
        guard ImgContainer.isImg(url) else { return "not a Garmin IMG" }
        guard ImgContainer.typSubFile(in: url) != nil else { return "no TYP inside" }
        guard let identity = ImgContainer.typHeader(in: url) else { return "the TYP inside could not be read" }
        // A style needs one.
        guard identity.familyID > 0 else { return "the TYP inside has no family id" }
        let name = FileTools.slugify(url.deletingPathExtension().lastPathComponent)
        let destination = folder.appendingPathComponent("\(name)-\(identity.familyID).typ")
        guard !written.contains(destination) else {
            return "\(destination.lastPathComponent) is already written from another map of this run"
        }
        if FileTools.exists(destination), !force {
            CLILog.line("\(Paths.display(destination)) already exists — pass --force to overwrite")
            return nil
        }
        do { try ImgContainer.extractTYP(from: url, to: destination) } catch { return ErrorWords.of(error) }
        written.insert(destination)
        CLILog.line(
            "\(Paths.display(destination))  \(Fmt.bytes(FileTools.size(of: destination)))"
                + "  family \(identity.familyID)"
        )
        return nil
    }

    private func notAFolder(_ url: URL) -> Int32 { CLIOutput.failure("not a folder: \(Paths.display(url))") }
}
