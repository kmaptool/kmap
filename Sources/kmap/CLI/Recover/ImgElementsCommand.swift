import Foundation

/// `kmap img-elements`: a map's elements in the binary form of mkgmap's reader.
struct ImgElementsCommand: CLICommand {
    let arguments: [String]

    /// The whole world where none is given. A box over 180 deg becomes 2.
    static func grounds(of boxes: [BBox]) -> [BBox] {
        let world = BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90)
        return boxes.isEmpty ? [world] : boxes.flatMap(\.sidesOf180)
    }

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["out", "ground", "res"], switches: ["extended", "coarse"])
        if let refused = flags.refusal("img-elements", positionals: 1) {
            return refused
        }
        guard let path = flags.positionals.first, let out = flags.value("out") else {
            return CLIOutput.refuse(
                "usage: kmap img-elements <map.img> --out <dump.bin>"
                    + " [--ground S,W,N,E]… [--extended] [--coarse] [--res=N]"
            )
        }
        if let refusal = OverwriteCheck.refusal(
            "img-elements",
            writing: [PathText.expand(out)],
            reading: [PathText.expand(path)]
        ) {
            return CLIOutput.refuse(refusal)
        }
        let specs = flags.values("ground")
        let boxes = specs.map(BoxArgument.of)
        if let bad = boxes.firstIndex(of: nil) {
            return CLIOutput.refuse("--ground=\(specs[bad]) is not a box in degrees: S,W,N,E with S < N and W < E")
        }
        guard flags.notWholeNumbers(["res"]).isEmpty, (flags.int("res") ?? 0) >= 0,
            (flags.int("res") ?? 0) <= GarminGrid.fullResolution
        else {
            return CLIOutput.refuse("--res must be a resolution, 0 to \(GarminGrid.fullResolution)")
        }
        guard FileTools.exists(PathText.expand(path)) else { return CLIOutput.failure("file not found: \(path)") }
        do {
            let started = Date()
            let dump = try ElementDumper(
                img: PathText.expand(path),
                grounds: Self.grounds(of: boxes.compactMap { $0 }).map { ImgGround($0) },
                extendedAreasAndPoints: flags.has("extended"),
                coarserLevels: flags.has("coarse"),
                resolution: flags.int("res")
            ).dump()
            try ElementDumpFile(url: PathText.expand(out)).write(dump)
            let seconds = Date().timeIntervalSince(started)
            CLILog.line(
                "\(dump.count) element(s), \(dump.cells.count) vertices in "
                    + String(format: "%.1f s", seconds)
            )
            CLIOutput.result([
                "out": .string(out), "elements": .int(dump.count),
                "vertices": .int(dump.cells.count),
                "seconds": .double(seconds)
            ])
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
