/// The raw values are the names of the command line and of the settings file.
enum ToolID: String, CaseIterable, Sendable {
    case mkgmap
    case patch = "mkgmap-patch"
    case sea
    case bounds
    case java
    case unzip

    /// The patch is compiled with a JDK against mkgmap, and mkgmap comes as a zip.
    var prerequisites: [ToolID] {
        switch self {
        case .patch: return [.java, .mkgmap]
        case .mkgmap: return [.unzip]
        case .sea, .bounds, .java, .unzip: return []
        }
    }

    var package: PackageManager.Need? {
        switch self {
        case .java: return .java
        case .unzip: return .unzip
        case .mkgmap, .patch, .sea, .bounds: return nil
        }
    }

    /// Whether 2 installs may get the same thing into the same place.
    func overlaps(_ other: ToolID) -> Bool {
        prerequisites.contains(other) || other.prerequisites.contains(self)
    }
}
