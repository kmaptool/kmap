import Foundation

struct Tif2hgtCommand: CLICommand {
    let arguments: [String]

    /// `N44E034` in degrees.
    static func corner(of cell: String) -> (lat: Int, lon: Int)? {
        guard cell.hasPrefix("N") || cell.hasPrefix("S") else { return nil }
        let body = cell.dropFirst()
        guard let east = body.firstIndex(where: { $0 == "E" || $0 == "W" }),
            cell.filter({ $0 == "+" || $0 == "-" }).isEmpty,
            let latDegrees = Int(body[..<east]), let lonDegrees = Int(cell[cell.index(after: east)...]),
            (0...90).contains(latDegrees), (0...180).contains(lonDegrees)
        else { return nil }
        return ((cell.hasPrefix("S") ? -1 : 1) * latDegrees, (cell[east] == "W" ? -1 : 1) * lonDegrees)
    }

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["dir", "out"])
        if let refused = flags.refusal("tif2hgt", positionals: 1) { return refused }
        guard let cell = flags.positionals.first, let directory = flags.value("dir"), let out = flags.value("out")
        else {
            return CLIOutput.refuse("usage: kmap tif2hgt <cell> --dir <tiles> --out <file.hgt>")
        }
        guard let (lat, lon) = Self.corner(of: cell) else {
            return CLIOutput.refuse("bad cell name: \(cell)")
        }
        let root = URL(fileURLWithPath: directory)
        guard FileTools.isDirectory(root) else { return CLIOutput.failure("folder not found: \(directory)") }
        if let refusal = OverwriteCheck.refusal(
            "tif2hgt",
            writing: [URL(fileURLWithPath: out)],
            reading: FileTools.contents(of: root, extension: "tif")
        ) {
            return CLIOutput.refuse(refusal)
        }
        let mosaic = HGTConversion.Mosaic { lat, lon in
            let file = root.appendingPathComponent("\(HGTName.of(lat: lat, lon: lon)).tif")
            return FileTools.exists(file) ? file : nil
        }
        do {
            let started = Date()
            let count = try HGTConversion.write(cell: (lat: lat, lon: lon), from: mosaic, to: URL(fileURLWithPath: out))
            let seconds = Date().timeIntervalSince(started)
            CLILog.line("\(count) node(s) written in " + String(format: "%.1f s", seconds))
            CLIOutput.result([
                "out": .string(out), "cell": .string(cell),
                "nodes": .int(count), "seconds": .double(seconds)
            ])
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
