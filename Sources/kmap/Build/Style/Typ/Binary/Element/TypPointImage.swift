/// 1 picture of a point.
struct TypPointImage {
    let width: Int
    let height: Int
    /// Nil for transparent.
    let palette: [String?]
    /// Indices into `palette`.
    let pixels: [[Int]]
}
