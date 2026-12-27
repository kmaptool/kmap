import Foundation

enum ElevationFetchSource {
    case tiled(any DEMTileSource)
    case gedtm(GEDTM30)
    /// Sources that follow each other in the list, and those after the first.
    case viewfinder(ViewfinderDEM, then: [ViewfinderDEM])

    var first: any DEMSource {
        switch self {
        case .tiled(let source): source
        case .gedtm(let source): source
        case .viewfinder(let source, _): source
        }
    }
}
