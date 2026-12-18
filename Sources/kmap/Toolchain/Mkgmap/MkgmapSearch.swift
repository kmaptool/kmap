import Foundation

struct MkgmapSearch {
    /// Most preferred first.
    let candidates: [URL]
    let configured: URL?

    init(settings: Settings) {
        let typed = settings.mkgmapJar.trimmingCharacters(in: .whitespaces)
        configured = typed.isEmpty ? nil : Paths.expand(typed)
        candidates = (configured.map { [$0] } ?? []) + [MkgmapPatch.jar, MkgmapRelease.jar]
    }

    /// Nil for a jar that does not run.
    static func version(of jar: URL, with java: JavaRuntime) -> String? {
        let output = ProcessProbe.capture(java.path, java.command(["-jar", jar.path, "--version"])) ?? ""
        // Not any line with the name: an error of Java has the path of the jar.
        return output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.lowercased().hasPrefix("mkgmap version") }
    }

    func first(for java: JavaRuntime) -> MkgmapJar? {
        for jar in candidates where FileTools.exists(jar) {
            // `--version` works, and the patched classes then fail.
            if PatchedJar.state(of: jar).isTooNew(for: java.major) { continue }
            if let version = Self.version(of: jar, with: java) { return MkgmapJar(url: jar, version: version) }
        }
        return nil
    }

    /// For the patch, of one of the revisions if there is any. A patched jar without its marker is
    /// left by an install cut short.
    func stock(of revisions: Set<String>) -> URL? {
        let jars = candidates.compactMap { jar -> (url: URL, revision: String)? in
            guard jar != MkgmapPatch.jar, !PatchedJar.state(of: jar).isPresent else { return nil }
            return MkgmapJar.revision(of: jar).map { (jar, $0) }
        }
        return (jars.first { revisions.contains($0.revision) } ?? jars.first)?.url
    }
}
