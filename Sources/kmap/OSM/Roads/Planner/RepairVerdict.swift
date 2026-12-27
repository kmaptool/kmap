import Foundation

/// The decision about a gap. A word is the value of the obstacle, or what the ground does.
enum RepairVerdict: Hashable, CustomStringConvertible {
    case joined
    /// A link over an obstacle.
    case bridged(String)
    /// The road was lengthened, and its end stays on the obstacle.
    case extended(String)
    case stopped(String)
    case tooHigh(String)
    case deadEnd
    case alongside
    case alreadyJoined
    case sameNode
    case wouldPull

    var description: String {
        switch self {
        case .joined: "joined"
        case .bridged(let word): "bridged over \(word.isEmpty ? "an obstacle" : word)"
        case .extended(let word): "extended past the \(word)"
        case .stopped(let word): "stopped by \(word)"
        case .tooHigh(let word): "stopped by \(word) over \(Int(RepairBlockage.tooHigh)) m high"
        case .deadEnd: "a dead end, noexit=yes"
        case .alongside: "running alongside"
        case .alreadyJoined: "already joined nearby"
        case .sameNode: "already the same node"
        case .wouldPull: "would pull another line off course"
        }
    }

    /// Whether the gap is closed.
    var isRepair: Bool {
        switch self {
        case .joined, .bridged, .extended: true
        case .stopped, .tooHigh, .deadEnd, .alongside, .alreadyJoined, .sameNode, .wouldPull: false
        }
    }
}
