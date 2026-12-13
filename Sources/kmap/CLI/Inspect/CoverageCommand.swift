import Foundation

/// `kmap coverage`: the holes between the tiles of a map. Exits 1 where there is one.
struct CoverageCommand: CLICommand {
    private static let defaultStepDegrees = 0.25

    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["step"], switches: ["quiet"])
        if let refused = flags.refusal("coverage", positionals: 1) { return refused }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap coverage <map.img> [--step \(Self.defaultStepDegrees)] [--quiet]")
        }
        let step = flags.double("step") ?? Self.defaultStepDegrees
        guard flags.notNumbers(["step"]).isEmpty, step > 0 else {
            return CLIOutput.refuse("--step must be a positive number of degrees")
        }
        guard step >= MapCoverage.finestStep else {
            return CLIOutput.refuse("--step=\(step) is below the precision of a coordinate")
        }
        let url = URL(fileURLWithPath: path)
        guard FileTools.exists(url) else { return CLIOutput.failure("file not found: \(path)") }
        // Its tiles would pass for those of a smaller map.
        guard !ImgContainer.isImg(url) || ImgContainer.isWhole(url, headers: false) else {
            return CLIOutput.failure("\(url.lastPathComponent) is cut short — its last files end past the end of it")
        }
        guard let report = MapCoverage.check(MapCoverage.tiles(in: url), step: step) else {
            return CLIOutput.failure(t("no map tiles found"))
        }
        return CoverageAnswer(report: report, map: url, step: step).give(listingTiles: !flags.has("quiet"))
    }
}
