import Foundation

/// A row of the draw order: a level, or a polygon in it.
enum DrawOrderRow: Equatable {
    case caption(String)
    /// `level` is nil for a polygon missing in the table.
    case polygon(code: Int, level: Int?)

    var code: Int? {
        if case .polygon(let code, _) = self { return code }
        return nil
    }

    /// The missing polygons first, as they are not drawn, then by level, in the order of the file.
    static func all(of source: TypSource) -> [DrawOrderRow] {
        var out: [DrawOrderRow] = []
        let missing = source.polygonsMissingFromDrawOrder
        if !missing.isEmpty {
            out.append(.caption(t("not in the draw order — never drawn")))
            out += missing.map { .polygon(code: $0, level: nil) }
        }
        let ordered = source.drawOrder.enumerated()
            .sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }
            .map(\.element)
        var level: Int?
        for entry in ordered {
            if entry.level != level { out.append(.caption(t("level %d", entry.level))) }
            level = entry.level
            out.append(.polygon(code: entry.code, level: entry.level))
        }
        return out
    }
}
