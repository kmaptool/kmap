import Foundation

struct RewriteTally {
    var copied = 0
    var rebuilt = 0
    var contourBlocks = 0

    var addedNodes = 0
    var addedWays = 0
    var barriers = 0
    var ferrataEnds = 0
    var repeatedVenues = 0
    var venueContacts = 0
    var renamed = 0
    var droppedDescriptions = 0

    static func += (tally: inout RewriteTally, other: RewriteTally) {
        tally.copied += other.copied
        tally.rebuilt += other.rebuilt
        tally.contourBlocks += other.contourBlocks
        tally.addedNodes += other.addedNodes
        tally.addedWays += other.addedWays
        tally.barriers += other.barriers
        tally.ferrataEnds += other.ferrataEnds
        tally.repeatedVenues += other.repeatedVenues
        tally.venueContacts += other.venueContacts
        tally.renamed += other.renamed
        tally.droppedDescriptions += other.droppedDescriptions
    }
}
