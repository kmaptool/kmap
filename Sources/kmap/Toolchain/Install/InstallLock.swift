import Foundation

/// 2 kmaps would share the download and the folder.
enum InstallLock: String {
    /// With its patch.
    case mkgmap = "mkgmap-install.lock"
    case java = "java-install.lock"

    var file: URL { Paths.locks.appendingPathComponent(rawValue) }

    private var refusal: String {
        switch self {
        case .mkgmap: return t("mkgmap is being installed or rebuilt — wait for it to end")
        case .java: return t("Java is being installed by another kmap process — wait for it to end")
        }
    }

    func hold() throws -> HeldLock {
        Folders.ensure(Paths.locks)
        guard let held = HeldLock(trying: file) else { throw InstallError(refusal) }
        return held
    }
}
