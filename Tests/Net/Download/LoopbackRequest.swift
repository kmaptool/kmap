#if !os(Windows)
import Foundation

struct LoopbackRequest {
    let method: String
    let path: String
    let headers: [String: String]

    func header(_ name: String) -> String? { headers[name.lowercased()] }
}
#endif
