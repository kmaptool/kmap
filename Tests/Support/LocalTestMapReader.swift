import Foundation

struct LocalTestMapReader: Decodable {
    let path: String
    /// minLat, minLon, maxLat, maxLon, in degrees.
    let ground: [Double]
    let elements: Int
    let vertices: Int
    /// MD5 of the dump in `ElementDumpFile`'s form.
    let md5: String
}
