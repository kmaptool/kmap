import Foundation

struct RecoverCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { true }

    func run() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["extract", "out", "sheet"], switches: ["more", "attach"])
        if let refused = flags.refusal("recover") { return refused }
        guard let path = flags.positionals.first, flags.positionals.count == 1 else {
            return CLIOutput.refuse(
                "usage: kmap recover <map.img> [--extract <file.pbf>]… [--more]"
                    + " [--out <style.typ.txt>] [--sheet <file>] [--attach]"
            )
        }
        let request = RecoverRequest(
            path: path,
            extracts: flags.values("extract").map { PathText.expand($0) },
            downloadsMore: flags.has("more"),
            out: flags.value("out"),
            sheet: flags.value("sheet")
        )
        if let refusal = request.refusal() { return CLIOutput.refuse(refusal) }
        guard flags.has("attach") else { return await recover(request, libraryStyle: nil) }
        do {
            try StyleRecovery.checkInputs(img: request.map, extracts: request.extracts)
        } catch {
            return CLIOutput.failure("recover: \(ErrorWords.of(error))")
        }
        // Not under `Interrupts`: Ctrl+C at the copyright question ends kmap.
        switch RecoverLibrary.entry(forMap: path) {
        case .ended(let code): return code
        case .style(let style):
            if let refusal = request.overwriting(style) { return CLIOutput.refuse(refusal) }
            return await recover(request, libraryStyle: style)
        }
    }

    private func recover(_ request: RecoverRequest, libraryStyle: URL?) async -> Int32 {
        await Interrupts.cancelling { await RecoverRun(request: request, libraryStyle: libraryStyle).run() }
    }
}
