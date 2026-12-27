import Foundation

/// The cost of the cells from a source.
struct SourceCost {
    static let nothing = SourceCost(size: .zero)

    /// Cells that the source has for certain. The sources after it are not used for them.
    var claimed: Set<DegreeCell> = []
    /// Cells that the source has, or may have where that is not known.
    var published = 0
    var size: DownloadSize?
    var archives = 0
    var note: String?

    static func nothing(left cells: Int) -> SourceCost {
        SourceCost(
            size: .zero,
            note: tn("the %d cell(s) left are open sea or unsurveyed — nothing to fetch", cells)
        )
    }

    static func unmeasured(_ cells: Int) -> SourceCost {
        SourceCost(published: cells, note: t("the source did not answer, so this is unmeasured"))
    }

    static func unreadable(_ cells: Int) -> SourceCost {
        SourceCost(published: cells, note: t("size not measured: the response of the source was not recognised"))
    }
}
