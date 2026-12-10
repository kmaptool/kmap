import Foundation

struct RescuedPoint: Sendable {
    let at: Int
    let kind: ElementKind
    let type: Int
    let way: Int64
    let tags: [String: String]
}
