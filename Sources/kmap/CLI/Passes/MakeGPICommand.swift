import Foundation

struct MakeGPICommand: CLICommand {
    let arguments: [String]

    static func pass(_ flags: CLIFlags, from source: URL, to destination: URL) throws -> MakeGPI {
        var gpi = MakeGPI(sources: [source], destination: destination)
        if let name = flags.value("codepage") {
            guard let page = CodePage.named(name) else { throw GPITrouble.unknownCodePage(name) }
            gpi.codePage = page
        }
        gpi.category = flags.value("category") ?? gpi.category
        if let language = flags.value("prefer") {
            gpi.language = language
            gpi.nameOrder = ["name:" + language, "name"]
        }
        gpi.showsOnMap = flags.has("show-on-map")
        gpi.hidden = HiddenTags(flags.values("exclude"))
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
        let gpi: MakeGPI
        do { gpi = try Self.pass(flags, from: source, to: destination) } catch {
            return CLIOutput.refuse(ErrorWords.of(error))
        }
        do {
            MakeGPIAnswer(report: try gpi.run(), destination: gpi.destination).give()
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
