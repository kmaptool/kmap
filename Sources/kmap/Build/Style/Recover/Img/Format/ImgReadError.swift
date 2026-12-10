import Foundation

enum ImgReadError: Error, CustomStringConvertible, LocalizedError {
    case noTiles
    case cutShort
    case malformed(String, String)
    var description: String {
        switch self {
        case .noTiles: return "no map tiles found — is this a Garmin .img?"
        case .cutShort: return "the map is cut short — its last files end past the end of it; download it again"
        case .malformed(let tile, let what): return "\(tile): \(what)"
        }
    }
}
