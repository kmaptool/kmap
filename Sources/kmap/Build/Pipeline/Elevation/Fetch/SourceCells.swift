import Foundation

struct SourceCells: BuildStep {
    let context: BuildContext
    let relief: Relief

    func left(to source: any DEMSource, named name: String? = nil) -> [DegreeCell] {
        let all = relief.ground.cells
        let left = relief.store.sources.left(all, to: source)
        if left.isEmpty {
            log.debug("nothing left for \(name ?? source.sourceID) — every cell is covered by earlier sources")
        } else if left.count < all.count {
            log.append(
                "\(all.count - left.count) cell(s) already covered by an earlier source — \(name ?? "this one") fills the \(left.count) left"
            )
        }
        return left
    }
}
