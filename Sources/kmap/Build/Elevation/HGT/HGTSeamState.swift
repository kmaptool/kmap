/// The dates of a tile and of those around it, before their edges were read.
struct HGTSeamState: Equatable {
    /// A digest of them.
    let dates: String
    /// Whether a later change shows in the dates. One within the tick of the clock of the disk
    /// does not.
    let showsChanges: Bool
}
