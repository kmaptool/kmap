import Foundation

enum ViewfinderTrouble: Error, CustomStringConvertible, LocalizedError {
    case noIndex(Int)
    case notCovered(String)
    case notInAnyArchive(String)
    /// Not sea: the archive that should hold the tile did not come or unpack.
    case unreachable(String, String)
    case cannotUnpack(String)
    /// Damaged, or not a zip.
    case unpackedInPart(String, Int32)

    var description: String {
        switch self {
        case .noIndex(let resolution):
            "no coverage index for view\(resolution), and the coverage map could not be read"
        case .notCovered(let area):
            "\(area) is outside every Viewfinder zone"
        case .notInAnyArchive(let area):
            "\(area) is not in any of the archives that claim to cover it"
        case .unreachable(let area, let why):
            "the archive holding \(area) could not be had: \(why)"
        case .cannotUnpack(let why):
            why
        case .unpackedInPart(let archive, let code):
            "\(archive) did not unpack whole (the unpacker said \(code))"
        }
    }
}
