import Foundation

struct TypgenAnswer {
    let palette: StylePalette
    let text: String
    let familyID: Int
    let out: URL?

    func give() throws {
        var data: [String: JSONValue] = [
            "polygons": .int(palette.polygons.count),
            "lines": .int(palette.lines.count),
            "familyID": .int(familyID)
        ]
        if let out {
            try FileTools.write(text, to: out)
            CLILog.line(
                "\(PathText.display(out))  \(palette.polygons.count)"
                    + " polygon(s), \(palette.lines.count) line(s), FID \(familyID)"
            )
            data["out"] = .string(out.path)
        } else {
            CLILog.line(text)
            data["text"] = .string(text)
        }
        CLIOutput.result(.object(data))
    }
}
