/// The bytes of a tile. A tile of 0 bytes is all nodata.
struct GEDTM30Span: Equatable, Sendable {
    let offset: Int64
    let count: Int
}
