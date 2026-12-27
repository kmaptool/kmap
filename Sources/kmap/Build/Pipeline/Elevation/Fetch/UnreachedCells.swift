/// Cells that a source did not give.
struct UnreachedCells {
    let source: String
    let cells: [DegreeCell]
    let reason: UnreachedReason

    /// Of one of the cells.
    var trouble: Error? {
        switch reason {
        case .cutShort(let error), .refused(let error): error
        case .unpublished: nil
        }
    }

    var isCutShort: Bool { if case .cutShort = reason { true } else { false } }

    static func unpublished(_ names: [String]) -> String {
        "\(names.count) tile(s) not published by the chosen sources (\(names.joined(separator: ", ")))"
            + " — no relief there in this build"
    }
}
