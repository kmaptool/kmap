import Foundation

struct SourceCells: BuildStep {
    let context: BuildContext
    let relief: Relief

    func left(to id: String, named name: String? = nil) -> [(lat: Int, lon: Int)] {
        let all = relief.ground.cells
        let left = relief.store.sources.left(all, to: id)
        if left.isEmpty {
            log.debug("nothing left for \(name ?? id) — every cell is already held")
        } else if left.count < all.count {
            log.append(
                "\(all.count - left.count) cell(s) already held by an earlier source — \(name ?? "this one") fills the \(left.count) left"
            )
        }
        return left
    }
}
