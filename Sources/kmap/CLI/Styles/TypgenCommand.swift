import Foundation

struct TypgenCommand: CLICommand {
    /// That of osm-carto.
    private static let defaultFamilyID = 6325

    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["fid", "out"])
        if let refused = flags.refusal("typgen", positionals: 1) { return refused }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap typgen <palette.txt> [--fid=N] [--out=FILE]")
        }
        let fid = flags.int("fid") ?? Self.defaultFamilyID
        guard !flags.has("fid") || flags.int("fid").map((1...65535).contains) == true else {
            return CLIOutput.refuse("--fid must be a whole number from 1 to 65535")
        }
        let source = PathText.expand(path)
        let points = sibling("points.txt", of: source), graphics = sibling("graphics.txt", of: source)
        if let refusal = OverwriteCheck.refusal(
            "typgen",
            writing: [flags.value("out").map(PathText.expand)],
            reading: [source, points, graphics]
        ) {
            return CLIOutput.refuse(refusal)
        }
        do {
            let palette = try StylePalette.read(text(of: source))
            let text = TypGenerator.text(
                from: palette,
                familyID: fid,
                points: try contents(of: points),
                graphics: try contents(of: graphics)
            )
            try TypgenAnswer(palette: palette, text: text, familyID: fid, out: flags.value("out").map(PathText.expand))
                .give()
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }

    private func sibling(_ name: String, of source: URL) -> URL {
        source.deletingLastPathComponent().appendingPathComponent(name)
    }

    private func contents(of url: URL) throws -> String {
        FileTools.exists(url) ? try text(of: url) : ""
    }

    private func text(of url: URL) throws -> String {
        guard let text = String(data: try Data(contentsOf: url), encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding, userInfo: [NSFilePathErrorKey: url.path])
        }
        return text
    }
}
