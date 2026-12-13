import Foundation

struct BuildRefusal: LocalizedError {
    let why: String

    var errorDescription: String? { why }
}
