/// 1 colour of a section and what it paints.
struct TypColourSlot: Equatable {
    /// As the fill, the casing, or the ink of a hatch.
    let role: String
    /// The `Xpm` tag of its block. A point has its night picture in a 2nd one.
    let tag: String
    /// In the palette of that block.
    let index: Int
    let colour: String?
}
