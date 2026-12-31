import Foundation

/// The new level of a polygon.
enum DrawOrderTarget {
    /// From the level on screen, nil for a polygon missing in the table.
    case step(Int, from: Int?)
    case typed(String)

    /// By the current file. A missing polygon gets level 1 at any step.
    func level(for code: Int, in source: TypSource) throws -> Int {
        let highest = Self.highest(for: code, in: source)
        switch self {
        case .step(let delta, let shown):
            // A polygon may be in the table twice, so the level of the row is used if the file
            // still has it.
            let levels = source.drawOrder.filter { $0.code == code }.map(\.level)
            guard let level = levels.first(where: { $0 == shown }) ?? levels.first else { return 1 }
            guard level + delta >= 1 else {
                throw TypLibraryError.failed(t("level 1 is painted first — there is nothing under it"))
            }
            guard delta < 0 || level + delta <= highest else {
                throw TypLibraryError.failed(t("level %d is already on top of everything", level))
            }
            return level + delta
        case .typed(let text):
            guard let wanted = Int(text), (1...highest).contains(wanted) else {
                throw TypLibraryError.failed(t("a level is a number from 1 to %d", highest))
            }
            return wanted
        }
    }

    /// 1 above the other polygons.
    private static func highest(for code: Int, in source: TypSource) -> Int {
        (source.drawOrder.filter { $0.code != code }.map(\.level).max() ?? 0) + 1
    }
}
