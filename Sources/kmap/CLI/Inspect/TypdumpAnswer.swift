import Foundation

struct TypdumpAnswer {
    let name: String
    let typ: TypBinary

    /// Returns 1 where none of the types is there.
    /// - Parameter types: empty for all.
    func give(_ kinds: [MapElementKind], only types: Set<Int>, drawOrder: Bool) -> Int32 {
        CLILog.line(name)
        CLILog.line("  " + t("code page %d · family %d · product %d", typ.codePage, typ.familyID, typ.productID))
        CLILog.line(
            "  "
                + t(
                    "%d polygon(s), %d line(s), %d point(s); %d of %d read exactly",
                    typ.polygons.count,
                    typ.lines.count,
                    typ.points.count,
                    typ.exactCount,
                    typ.all.count
                )
        )
        var listed: [String: JSONValue] = [:]
        var isFound = types.isEmpty
        for kind in kinds {
            let elements = typ.elements(kind).filter { types.isEmpty || types.contains($0.code) }
            listed[kind.ruleFile] = .array(elements.map(asData))
            guard !elements.isEmpty else { continue }
            isFound = true
            CLILog.line("\n@@ \(kind.ruleFile)")
            for element in elements { CLILog.line("  " + line(of: element)) }
        }
        if !isFound {
            let codes = types.sorted().map { String(format: "0x%02x", $0) }.joined(separator: ", ")
            CLILog.line(t("nothing found for \"%@\"", codes))
        }
        if drawOrder {
            CLILog.line("\n@@ " + t("draw order"))
            for entry in typ.drawOrder {
                CLILog.line(String(format: "  0x%05x  level %d", entry.code, entry.level))
            }
        }
        CLIOutput.result([
            "file": .string(name),
            "codePage": .int(typ.codePage),
            "familyID": .int(typ.familyID),
            "productID": .int(typ.productID),
            "counts": [
                "polygons": .int(typ.polygons.count), "lines": .int(typ.lines.count),
                "points": .int(typ.points.count), "exact": .int(typ.exactCount),
                "all": .int(typ.all.count)
            ],
            "elements": .object(listed),
            "drawOrder": .array(typ.drawOrder.map { ["code": .int($0.code), "level": .int($0.level)] })
        ])
        return isFound ? 0 : CLIExit.failed
    }

    private func line(of element: TypBinary.Element) -> String {
        var parts: [String] = [String(format: "0x%05x", element.code)]
        let colours = element.colours.map { $0 ?? "—" }
        if !colours.isEmpty { parts.append(colours.joined(separator: " ")) }
        if let width = element.lineWidth { parts.append("w\(width)") }
        if let border = element.borderWidth, border > 0 { parts.append("b\(border)") }
        if element.bitmap != nil { parts.append("\(element.bitmapHeight)px") }
        if element.dayImage != nil { parts.append("icon") }
        if !element.exact { parts.append("~") }
        let label = element.labels.first.map { " \($0.text)" } ?? ""
        return parts.joined(separator: "  ") + label
    }

    private func asData(_ element: TypBinary.Element) -> JSONValue {
        [
            "code": .int(element.code),
            "hex": .string(String(format: "0x%05x", element.code)),
            "colours": .array(element.colours.map { $0.map(JSONValue.string) ?? .null }),
            "lineWidth": .of(element.lineWidth),
            "borderWidth": .of(element.borderWidth),
            "bitmapHeight": element.bitmap == nil ? .null : .int(element.bitmapHeight),
            "hasIcon": .bool(element.dayImage != nil),
            "exact": .bool(element.exact),
            "labels": .array(element.labels.map { ["language": .int($0.language), "text": .string($0.text)] })
        ]
    }
}
