import Foundation

struct PatchSource {
    let context: InstallContext
    /// By revision.
    let releases: [String: PinnedDownload]
    let revision: String
    let staging: URL

    static func apply(_ edits: [PatchEdit], under src: URL, revision: String) throws {
        for edit in edits {
            let file = src.appendingPathComponent(edit.file)
            guard var text = try? String(contentsOf: file, encoding: .utf8) else {
                throw InstallError("missing source file \(edit.file)")
            }
            guard let found = text.range(of: edit.anchor) else {
                throw InstallError("r\(revision) has changed \(edit.file) — the patch needs revisiting")
            }
            text.replaceSubrange(found, with: edit.replacement)
            try FileTools.write(text, to: file)
        }
    }

    /// Returns the `src` folder.
    func prepare(_ edits: [PatchEdit]) async throws -> URL {
        let src = try await unpack(try await fetch())
        try Self.apply(edits, under: src, revision: revision)
        context.log.append("\(edits.count) edit(s) applied to \(Set(edits.map(\.file)).count) file(s)")
        return src
    }

    /// The zip is kept beside the jar, so that the next patch needs no network.
    private func fetch() async throws -> (zip: URL, kept: URL) {
        guard let pinned = releases[revision] else {
            throw InstallError(
                t(
                    "the patch is built for mkgmap r%@ only, and this mkgmap is r%@",
                    releases.keys.sorted().joined(separator: ", r"),
                    revision
                )
            )
        }
        let kept = MkgmapRelease.folder.appendingPathComponent(pinned.file)
        let zip = staging.appendingPathComponent(pinned.file)
        if FileTools.exists(kept), (try? pinned.verify(kept)) != nil {
            try FileTools.copy(kept, to: zip)
        } else {
            FileTools.removeIfPresent(kept)
            try await Downloader(log: context.log).download(
                url: pinned.url,
                to: zip,
                connections: Downloader.connections
            )
            try pinned.verify(zip)
        }
        return (zip, kept)
    }

    private func unpack(_ source: (zip: URL, kept: URL)) async throws -> URL {
        try await context.unpack(source.zip, into: staging)
        if !FileTools.exists(source.kept) {
            Folders.ensure(source.kept.deletingLastPathComponent())
            try? FileTools.copy(source.zip, to: source.kept)
        }
        let entries = (try? FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)) ?? []
        guard
            let root = entries.first(where: { $0.lastPathComponent.hasPrefix("mkgmap-r") && $0.pathExtension != "zip" })
        else { throw InstallError("the source archive did not unpack as expected") }
        return root.appendingPathComponent("src")
    }
}
