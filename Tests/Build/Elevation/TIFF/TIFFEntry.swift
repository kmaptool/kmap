@testable import kmap

/// A tag of a file under construction.
struct TIFFEntry {
    let tag: Int
    let type: TIFFFieldType
    let count: Int
    let bytes: [UInt8]
}
