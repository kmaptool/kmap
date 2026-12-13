import Foundation

struct MakeGPICommand: CLICommand {
    let arguments: [String]

    static func pass(_ flags: CLIFlags, from source: URL, to destination: URL) -> MakeGPI {
        var gpi = MakeGPI(source: source, destination: destination)
        gpi.codepage = flags.value("codepage") ?? gpi.codepage
        gpi.category = flags.value("category") ?? gpi.category
        gpi.prefer = flags.value("prefer") ?? gpi.prefer
        gpi.showOnMap = flags.has("show-on-map")
        gpi.exclude = flags.values("exclude")
        return gpi
    }

    func run() -> Int32 {
        let flags = CLIFlags(
            arguments,
            valued: ["codepage", "category", "prefer", "exclude"],
            switches: ["show-on-map"]
        )
        if let refused = flags.refusal("make-gpi", positionals: 2) {
            return refused
        }
        let files = flags.positionals
        guard files.count >= 2 else {
            return CLIOutput.refuse(
                "usage: kmap make-gpi <in.osm.pbf> <out.gpi> [--codepage cp1251]"
                    + " [--category NAME] [--prefer ru] [--show-on-map] [--exclude k=v,...]"
            )
        }
        let source = URL(fileURLWithPath: files[0]), destination = URL(fileURLWithPath: files[1])
        if let refusal = OverwriteCheck.refusal("make-gpi", writing: [destination], reading: [source]) {
            return CLIOutput.refuse(refusal)
        }
        let excluded = flags.values("exclude").flatMap { $0.split(separator: ",") }
        if let word = excluded.first(where: { $0.split(separator: "=", maxSplits: 1).count < 2 }) {
            return CLIOutput.refuse("--exclude: \(word) is not key=value or key=*")
        }
        let gpi = Self.pass(flags, from: source, to: destination)
        guard MakeGPI.codePage(named: gpi.codepage) != nil else {
            return CLIOutput.refuse(MakeGPI.Trouble.unknownCodePage(gpi.codepage).description)
        }
        do {
            MakeGPIAnswer(report: try gpi.run(), destination: gpi.destination).give()
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
