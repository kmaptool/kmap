/// Range support, by the answer of a server.
enum RangeSupport {
    case promised
    /// Nothing: a server or a proxy may leave it out.
    case unsaid
    case none

    /// - Parameter header: the value of `Accept-Ranges`.
    init(_ header: String?) {
        self =
            switch header?.lowercased() {
            case nil: .unsaid
            case "none": .none
            default: .promised
            }
    }
}
