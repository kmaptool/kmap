import Foundation

enum ElevationFetchSource {
    case direct(any DEMSource)
    case viewfinder([Int])

    var firstSource: String? {
        switch self {
        case .direct(let source): source.sourceID
        case .viewfinder(let resolutions): resolutions.first.map(ViewfinderDEM.sourceID)
        }
    }
}
