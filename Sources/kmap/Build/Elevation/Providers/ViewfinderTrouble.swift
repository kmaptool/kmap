import Foundation

enum ViewfinderTrouble: Error, CustomStringConvertible, LocalizedError {
    case noIndex(ViewfinderDEM)
    case notCovered(DegreeCell)
    case notInAnyArchive(DegreeCell)
    /// Not sea: the archive that should have the tile did not come or unpack.
    case unreachable(DegreeCell, String)
    /// The other archives are not requested either: the server fails.
    case serverFails(DegreeCell, String)
    /// Nothing here unpacks an archive. The note has what to install.
    case noUnpacker(String)
    case unpackedInPart(String, Int32)
    /// Its file is in an archive, and is not a tile.
    case noTile(DegreeCell)

    var isSea: Bool {
        switch self {
        case .notCovered, .notInAnyArchive: true
        case .noIndex, .unreachable, .serverFails, .noUnpacker, .unpackedInPart, .noTile: false
        }
    }

    /// Whether the source fails for the other cells too.
    var isOfTheSource: Bool {
        switch self {
        case .noIndex, .serverFails, .noUnpacker: true
        case .notCovered, .notInAnyArchive, .unreachable, .unpackedInPart, .noTile: false
        }
    }

    var description: String {
        switch self {
        case .noIndex(let source):
            "no coverage index for \(source.sourceID), and the coverage map could not be read"
        case .notCovered(let cell):
            "\(cell.name) is outside every Viewfinder zone"
        case .notInAnyArchive(let cell):
            "\(cell.name) is not in any of the archives listed for this cell"
        case .unreachable(let cell, let why), .serverFails(let cell, let why):
            "\(cell.name) could not be obtained from the archive: \(why)"
        case .noUnpacker(let note):
            "the Viewfinder archives cannot be unpacked — \(note)"
        case .unpackedInPart(let archive, let code):
            "\(archive) did not unpack whole (unpacker exit code \(code))"
        case .noTile(let cell):
            "\(cell.name) in the archive has the wrong size for a tile"
        }
    }
}
