import Foundation

struct BuildControlState {
    var cancelled = false
    var settling = false
    var stops: [@Sendable () -> Void] = []
}
