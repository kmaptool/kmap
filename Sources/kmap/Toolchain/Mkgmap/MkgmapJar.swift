import Foundation

struct MkgmapJar: Equatable {
    let url: URL
    let version: String

    /// Nil for a file that is no mkgmap.
    static func revision(of jar: URL) -> String? {
        guard let entry = Archive.current?.read("mkgmap-version.properties", from: jar) else { return nil }
        return ProcessProbe.capture(entry.executable, entry.arguments)?
            .allMatches("svn.version: ([0-9]+)").first?.allMatches("[0-9]+").first
    }

    /// As the manifest of a jar names them.
    static func libraries(beside jar: URL) -> URL {
        jar.deletingLastPathComponent().appendingPathComponent("lib", isDirectory: true)
    }
}
