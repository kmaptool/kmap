import Foundation

struct Tif2hgtCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["dir", "out"])
        if let refused = flags.refusal("tif2hgt", positionals: 1) { return refused }
        guard let name = flags.positionals.first, let directory = flags.value("dir"), let out = flags.value("out")
        else {
            return CLIOutput.refuse("usage: kmap tif2hgt <cell> --dir <tiles> --out <file.hgt>")
        }
        guard let cell = DegreeCell(name: name) else { return CLIOutput.refuse("bad cell name: \(name)") }
        let root = URL(fileURLWithPath: directory)
        guard FileTools.isDirectory(root) else { return CLIOutput.failure("folder not found: \(directory)") }
        if let refusal = OverwriteCheck.refusal(
            "tif2hgt",
            writing: [URL(fileURLWithPath: out)],
            reading: FolderListing.contents(of: root, extension: "tif")
        ) {
            return CLIOutput.refuse(refusal)
        }
        let mosaic = ElevationMosaic { cell in
            let file = root.appendingPathComponent("\(cell.name).tif")
            return FileTools.exists(file) ? file : nil
        }
        do {
            let started = Date()
            let count = try HGTConversion(mosaic: mosaic).write(cell, to: URL(fileURLWithPath: out))
            let seconds = Date().timeIntervalSince(started)
            for neighbour in ElevationMosaic.sources(of: cell) {
                guard let error = mosaic.failure(neighbour) else { continue }
                CLILog.error("\(neighbour.name): left out of the edge matching — \(ErrorWords.of(error))")
            }
            CLILog.line("\(count) node(s) written in " + String(format: "%.1f s", seconds))
            CLIOutput.result([
                "out": .string(out), "cell": .string(name),
                "nodes": .int(count), "seconds": .double(seconds)
            ])
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
