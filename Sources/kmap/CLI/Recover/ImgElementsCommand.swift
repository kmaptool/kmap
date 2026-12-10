import Foundation

/// `kmap img-elements`: a map's elements in the binary form of mkgmap's reader.
struct ImgElementsCommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLI.Flags(arguments, valued: ["out", "ground", "res"])
        if let refused = flags.refusal(
            "img-elements",
            knows: ["out", "ground", "res", "extended", "coarse"],
            positionals: 1
        ) {
            return refused
        }
        guard let path = flags.positionals.first, let out = flags.value("out") else {
            return CLIOutput.refuse(
                "usage: kmap img-elements <map.img> --out <dump.bin>"
                    + " [--ground a,b,c,d]… [--extended] [--coarse] [--res=N]"
            )
        }
        var grounds: [BBox] = []
        for spec in flags.values("ground") {
            let parts = spec.split(separator: ",").compactMap { Double($0) }
            guard parts.count == 4 else {
                return CLIOutput.refuse("bad --ground: \(spec)")
            }
            grounds.append(BBox(minLon: parts[1], minLat: parts[0], maxLon: parts[3], maxLat: parts[2]))
        }
        if grounds.isEmpty { grounds = [BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90)] }
        guard flags.notNumbers(["res"]).isEmpty, (flags.int("res") ?? 0) >= 0,
            (flags.int("res") ?? 0) <= GarminGrid.fullResolution
        else {
            return CLIOutput.refuse("--res must be a resolution, 0 to \(GarminGrid.fullResolution)")
        }
        do {
            let started = Date()
            let dump = try ElementDumper(
                img: Paths.expand(path),
                grounds: grounds.map { ImgGround($0) },
                extendedAreasAndPoints: flags.has("extended"),
                coarserLevels: flags.has("coarse"),
                resolution: flags.int("res")
            ).dump()
            try ElementDumpFile(url: Paths.expand(out)).write(dump)
            let seconds = Date().timeIntervalSince(started)
            CLILog.line(
                "\(dump.count) element(s), \(dump.cells.count) vertice(s) in "
                    + String(format: "%.1f s", seconds)
            )
            CLIOutput.result([
                "out": .string(out), "elements": .int(dump.count),
                "vertices": .int(dump.cells.count),
                "seconds": .double(seconds)
            ])
            return 0
        } catch {
            return CLIOutput.failure("\(CLIOutput.said(error))")
        }
    }
}
