enum TIFFPredictor: Int {
    case none = 1
    /// Each sample is the difference from its left neighbour.
    case horizontal = 2
    /// A row's bytes are grouped by significance, then each is the difference from the 1 before it.
    case floatingPoint = 3
}
