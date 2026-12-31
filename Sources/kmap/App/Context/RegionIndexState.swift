import Foundation

enum RegionIndexState: Equatable {
    case idle, loading, ready, failed(String)
}
