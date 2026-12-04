import Foundation

/// `kmap typgen`: the TYP source of a palette table.
extension CLI {
    /// That of osm-carto.
    private static let defaultFamilyID = 6325

    static func typgen(_ arguments: [String]) -> Int32 {
        let flags = Flags(arguments, valued: ["fid", "out"])
        if let refused = flags.refusal("typgen", knows: ["fid", "out"], positionals: 1) { return refused }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse("typgen needs a palette.txt path")
        }
        // `flatMap(Int.init)` would take `Int(hex:)`.
        let fid = flags.int("fid") ?? defaultFamilyID
        // 2 TYPs with 1 id hide each other. The id has 16 bits.
        guard !flags.has("fid") || flags.int("fid").map((1...65535).contains) == true else {
            return CLIOutput.refuse("--fid must be a whole number from 1 to 65535")
        }
        do {
            let source = Paths.expand(path)
            let palette = try StylePalette.read(String(contentsOf: source, encoding: .utf8))
            // Icons and patterns are beside the table.
            let text = TypGenerator.text(
                from: palette,
                familyID: fid,
                points: sibling("points.txt", of: source),
                graphics: sibling("graphics.txt", of: source)
            )
            if let out = flags.value("out") {
                let destination = Paths.expand(out)
                try FileTools.write(text, to: destination)
                CLILog.line(
                    "\(Paths.display(destination))  \(palette.polygons.count)"
                        + " polygon(s), \(palette.lines.count) line(s), FID \(fid)"
                )
                CLIOutput.result([
                    "out": .string(destination.path),
                    "polygons": .int(palette.polygons.count),
                    "lines": .int(palette.lines.count),
                    "familyID": .int(fid)
                ])
            } else {
                CLILog.line(text)
                CLIOutput.result([
                    "polygons": .int(palette.polygons.count),
                    "lines": .int(palette.lines.count),
                    "familyID": .int(fid),
                    "text": .string(text)
                ])
            }
            return 0
        } catch {
            return CLIOutput.failure("\(CLIOutput.said(error))")
        }
    }

    private static func sibling(_ name: String, of source: URL) -> String {
        let url = source.deletingLastPathComponent().appendingPathComponent(name)
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
