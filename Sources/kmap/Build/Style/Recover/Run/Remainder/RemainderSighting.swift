import Foundation

struct RemainderSighting: Equatable {
    /// Its detail-level elements on the ground read; 0 for a code drawn only off it or only zoomed
    /// out.
    var elements = 0
    /// Its witnesses, zoomed-out levels included.
    var sources = 0
    var meant = 0
    /// Left for disagreeing witnesses, not too few.
    var mixed = false

    /// Whether a region drawing the code `drawn` times may settle it at the ground's rates: 1 more
    /// sighting and enough to witness. Disagreeing witnesses, or half meaning nothing, stay so.
    func maySettle(drawn: Int) -> Bool {
        let fewest = DeriveThresholds.fewestWitnesses
        guard !mixed, meant * 2 >= sources else { return false }
        // No rate to go by: never drawn on the ground, or too few elements to witness. Drawn often
        // enough to witness is a chance.
        if elements == 0 || (sources == 0 && elements < fewest) { return drawn >= fewest }
        // An element is 1 sighting at most, whatever the zoomed-out levels added.
        let seen = min(meant, elements)
        return drawn * seen >= elements && seen * (elements + drawn) >= fewest * elements
    }
}
