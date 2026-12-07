import Foundation

/// A family id given by hand is kept for its map, so it is given to no other.
struct FamilyIDKeeping: BuildStep {
    let context: BuildContext

    /// One another map holds is warned of: the 2 hide each other on a device.
    func keep() {
        let key = BuildRecipe.identityKey(recipe.regions)
        let id = recipe.familyID
        // For this run only: stored, the next build would move it again. A pending note waits for
        // the map's own id.
        if BuildRecipe.reservedFamilyIDs.contains(id) {
            log.warn("family id \(id) is mkgmap's own default: a map another tool built with it hides this one")
            return
        }
        // A stored reserved id was replaced in silence.
        let stored = settings.settings.familyIDs[key]
        let replaced = stored.flatMap { BuildRecipe.reservedFamilyIDs.contains($0) && $0 != id ? $0 : nil }
        if let old = settings.movedFamilyID(for: key) ?? replaced {
            log.warn(
                "family id \(old) is mkgmap's own default, shared with maps other tools build:"
                    + " this map is \(id) from now on — remove its old copy from the device"
            )
            settings.update { $0.movedFamilyIDs[key] = nil }
        }
        guard settings.settings.familyIDs[key] != id else { return }
        // Another kmap may have given it out since.
        var other: String?
        settings.update { settings in
            other = settings.familyIDs.first { $0.key != key && $0.value == id }?.key
            settings.familyIDs[key] = id
        }
        if let other { log.warn("family id \(id) is also the map of \(other)'s: a device shows only 1 of the 2") }
    }
}
