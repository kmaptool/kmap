import Foundation

struct TypinfoListing {
    /// The style, the search index and the map set.
    private static let listedSubFiles: Set<String> = ["TYP", "MDR", "MPS"]

    let url: URL

    func give() -> JSONValue {
        let directory = ImgContainer.directory(of: url)
        let listed = directory.filter { Self.listedSubFiles.contains($0.ext.uppercased()) }
        CLILog.line("  \(directory.count) sub-file(s)")
        for sub in listed {
            CLILog.line("    \(sub.fullName)  \(Fmt.bytes(Int64(sub.size)))  \(sub.blocks.count) block(s)")
        }
        let ladders = ZoomLadders(of: url, in: directory)
        for line in ladders.lines { CLILog.line(line) }
        let hasTyp = directory.contains { $0.ext.uppercased() == "TYP" }
        let header = ImgTyp.header(in: url, files: directory)
        let identity = header.flatMap { $0.familyID > 0 ? $0 : nil }
        if let identity {
            CLILog.line(
                "  TYP: family \(identity.familyID), product \(identity.productID),"
                    + " \(Fmt.bytes(Int64(identity.size)))"
            )
        } else if hasTyp {
            CLILog.line(
                header == nil
                    ? "  TYP present but its header could not be read" : "  TYP present but without a family id"
            )
        } else {
            CLILog.line("  no TYP inside")
        }
        return [
            "file": .string(url.lastPathComponent),
            "path": .string(url.path),
            "found": true,
            "isIMG": true,
            "subFiles": .int(directory.count),
            "listed": .array(
                listed.map {
                    ["name": .string($0.fullName), "bytes": .int($0.size), "blocks": .int($0.blocks.count)]
                }
            ),
            "ladders": ladders.asData,
            "unreadableTiles": .int(ladders.unreadable),
            "hasTYP": .bool(hasTyp),
            "typ": identity.map {
                ["family": .int($0.familyID), "product": .int($0.productID), "bytes": .int($0.size)]
            } ?? .null
        ]
    }
}
