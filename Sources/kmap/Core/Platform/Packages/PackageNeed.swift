/// A program that kmap needs and does not install itself.
enum PackageNeed: Equatable {
    case java, unzip

    /// For a message without a command.
    var spokenName: String {
        switch self {
        case .java: return "a Java runtime"
        case .unzip: return "unzip"
        }
    }

    /// The page of the publisher, without a scheme. Nil for unzip: every supported system opens a zip.
    var homepage: String? {
        switch self {
        case .java: return "adoptium.net"
        case .unzip: return nil
        }
    }
}
