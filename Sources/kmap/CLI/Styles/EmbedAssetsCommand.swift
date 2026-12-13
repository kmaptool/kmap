import Foundation

struct EmbedAssetsCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["assets", "out"])
        if let refused = flags.refusal("embed-assets", positionals: 0) { return refused }
        let root = URL(fileURLWithPath: flags.value("assets") ?? AssetEmbedder.defaultRoot)
        let out = URL(fileURLWithPath: flags.value("out") ?? AssetEmbedder.defaultOutput)
        let assets = AssetEmbedder.assets.map { root.appendingPathComponent($0.path) }
        if let refusal = OverwriteCheck.refusal("embed-assets", writing: [out], reading: assets) {
            return CLIOutput.refuse(refusal)
        }
        do {
            let text = try AssetEmbedder.render(from: root)
            try FileTools.write(text, to: out)
            CLILog.line(t("wrote %@ (%@)", out.path, Fmt.bytes(Int64(text.utf8.count))))
            CLIOutput.result(["out": .string(out.path), "bytes": .int(text.utf8.count)])
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }
}
