/// What a pass does with the parts of each blob it reads.
enum BlobNotes: Sendable {
    /// They are kept for the later passes.
    case learning(BlobPartsLog)
    /// They are compared with the known ones: a blob left out by a false header is objects lost.
    case known([OSMParts])

    /// - Parameter blob: its number in the pass.
    func note(_ blob: Int, holds held: OSMParts) throws {
        switch self {
        case .learning(let log): log.note(blob, holds: held)
        case .known(let parts): if !held.isSubset(of: parts[blob]) { throw PBFError.unsorted }
        }
    }

    /// After a whole pass only.
    func keep() throws {
        if case .learning(let log) = self { try log.keep() }
    }
}
