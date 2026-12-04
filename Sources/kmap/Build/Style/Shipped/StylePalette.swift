import Foundation

/// A shipped style as colours by kmap's type codes. The TYP is generated from it.
struct StylePalette {
    var name = ""
    var summary = ""
    private(set) var polygons: [PalettePolygon] = []
    private(set) var lines: [PaletteLine] = []

    /// A line it cannot read is an error: without its colour the device would draw the type its
    /// own way.
    static func read(_ text: String) throws -> StylePalette {
        var out = StylePalette()
        for (number, raw) in text.components(separatedBy: "\n").enumerated() {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            // ` # ` and not `#`, which starts every colour.
            if let note = line.range(of: " # ") {
                line = String(line[..<note.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            func fail(_ why: String) -> PaletteError {
                PaletteError.badLine(number + 1, text: line, why: why)
            }
            switch parts.first {
            case "name":
                out.name = parts.dropFirst().joined(separator: " ")
            case "summary":
                out.summary = parts.dropFirst().joined(separator: " ")
            case "poly":
                guard parts.count >= 5, let code = hex(parts[1]),
                    let level = Int(parts[2]), isColour(parts[3])
                else { throw fail("expected: poly <code> <level> <day> [night] <name>") }
                let hasNight = isColour(parts[4])
                let name = parts.dropFirst(hasNight ? 5 : 4).joined(separator: " ")
                guard !name.isEmpty else { throw fail("no name") }
                out.polygons.append(
                    PalettePolygon(
                        code: code,
                        level: level,
                        day: parts[3],
                        night: hasNight ? parts[4] : parts[3],
                        name: name
                    )
                )
            case "line":
                guard parts.count >= 4, let code = hex(parts[1]),
                    let width = Int(parts[2]), isColour(parts[3])
                else { throw fail("expected: line <code> <width> <day> [casing] <name>") }
                let hasCasing = parts.count > 4 && isColour(parts[4])
                let name = parts.dropFirst(hasCasing ? 5 : 4).joined(separator: " ")
                guard !name.isEmpty else { throw fail("no name") }
                out.lines.append(
                    PaletteLine(
                        code: code,
                        width: width,
                        day: parts[3],
                        casing: hasCasing ? parts[4] : nil,
                        name: name
                    )
                )
            default:
                throw fail("unknown kind \(parts.first ?? "")")
            }
        }
        return out
    }

    private static func isColour(_ s: String) -> Bool {
        s.count == 7 && s.hasPrefix("#") && s.dropFirst().allSatisfy(\.isHexDigit)
    }

    /// Not `Int.init?(hex:)`, which `flatMap(Int.init)` would capture.
    private static func hex(_ text: String) -> Int? {
        let body = text.hasPrefix("0x") ? String(text.dropFirst(2)) : text
        return Int(body, radix: 16)
    }
}
