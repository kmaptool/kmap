import Foundation

struct TypdumpCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(
            arguments,
            valued: ["type"],
            switches: ["all", "polygons", "lines", "points", "draw-order"]
        )
        if let refused = flags.refusal("typdump", positionals: 1) {
            return refused
        }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse(
                "usage: kmap typdump <file.typ|map.img> [--polygons] [--lines] [--points]"
                    + " [--draw-order] [--all] [--type=0xNN]"
            )
        }
        let url = Paths.expand(path)
        guard FileTools.exists(url) else { return CLIOutput.failure("file not found: \(path)") }
        let isMap = ImgContainer.isImg(url)
        let found: TypBinary?
        do {
            found = isMap ? try ImgContainer.decodedTyp(in: url) : try TypBinary.read(url)
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
        guard let typ = found else {
            return CLIOutput.failure("\(url.lastPathComponent): " + t("no TYP inside"))
        }
        let name = isMap ? url.deletingPathExtension().lastPathComponent + ".typ" : url.lastPathComponent
        var wanted = Set<Int>()
        for text in flags.values("type") {
            let digits = text.lowercased().hasPrefix("0x") ? text.dropFirst(2) : text[...]
            guard digits.allSatisfy(\.isHexDigit), let type = Int(digits, radix: 16) else {
                return CLIOutput.refuse("--type=\(text) is not a hex type")
            }
            wanted.insert(type)
        }
        return TypdumpAnswer(name: name, typ: typ).give(
            kinds(flags, wanted: wanted),
            only: wanted,
            drawOrder: flags.has("all") || flags.has("draw-order")
        )
    }

    private func kinds(_ flags: CLIFlags, wanted: Set<Int>) -> [MapElementKind] {
        let named = [("polygons", MapElementKind.polygon), ("lines", .line), ("points", .point)]
            .filter { flags.has("all") || flags.has($0.0) }
            .map(\.1)
        return named.isEmpty && !wanted.isEmpty ? [.polygon, .line, .point] : named
    }
}
