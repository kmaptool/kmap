/// The choices changed in an editor. Another kmap may have changed the others meanwhile.
struct ChoicesEdit {
    /// As opened. Nil where they differ from the file, so that all are written.
    let old: BuildChoices?
    let new: BuildChoices

    var isEmpty: Bool { old == new }

    func applied(to current: BuildChoices) -> BuildChoices {
        guard let old else { return new }
        var out = current
        func take<T: Equatable>(_ choice: WritableKeyPath<BuildChoices, T>) {
            if new[keyPath: choice] != old[keyPath: choice] { out[keyPath: choice] = new[keyPath: choice] }
        }
        take(\.styleID)
        take(\.contours)
        take(\.contourInterval)
        take(\.demLayer)
        take(\.fixSummits)
        take(\.demSources)
        take(\.labelLanguageID)
        take(\.codePage)
        take(\.routable)
        take(\.healRoadEnds)
        take(\.searchIndex)
        take(\.splitNameIndex)
        take(\.houseNumbers)
        take(\.generateSea)
        take(\.productName)
        take(\.descriptions)
        take(\.customPOIs)
        take(\.hiddenFeatures)
        take(\.format)
        take(\.theme)
        take(\.shapeOverlap)
        take(\.landOverlap)
        out.landOverlap = min(out.landOverlap, out.shapeOverlap)
        // Together, as a plan is of its own ladder.
        if (new.levelsID, new.zoomPlanID) != (old.levelsID, old.zoomPlanID) {
            (out.levelsID, out.zoomPlanID) = (new.levelsID, new.zoomPlanID)
        }
        // Together, as the number of files is only for 1 of the modes, and is 1 in the others.
        if (new.splitMode, new.parts) != (old.splitMode, old.parts) {
            (out.splitMode, out.parts) = (new.splitMode, new.parts)
        }
        return out
    }
}
