import Foundation

enum MkgmapPatch {
    /// Raise with every change of the edits: a lower one is built again.
    static let version = 28

    static let jarName = "mkgmap-patched.jar"

    static var jar: URL { MkgmapRelease.folder.appendingPathComponent(jarName) }
}
