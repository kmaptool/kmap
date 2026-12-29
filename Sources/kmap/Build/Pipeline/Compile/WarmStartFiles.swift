import Foundation

/// The caches, recordings and refusal marks of the warm start.
enum WarmStartFiles {
    /// Touched on each read, so this counts from the last use.
    static let staleAfter: TimeInterval = 86400

    /// A JVM writes its recording on exit, so an older one is from a run that stopped.
    static let recordingStaleAfter: TimeInterval = 3600

    /// Not the jar's folder, which may not be writable.
    static var directory: URL { Paths.cache.appendingPathComponent("warm-start", isDirectory: true) }

    /// Never read under another JVM, jar, heap or options. Named by the jar's key first.
    static func cacheFile(
        java: JavaRuntime,
        jar: URL,
        heapGB: Int,
        in directory: URL = directory,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        // The file changes when mkgmap is replaced, not the link.
        let target = FileTools.resolvingLinks(jar)
        let stamp = FileTools.modified(of: target).map { Int($0.timeIntervalSince1970) } ?? 0
        // A rebuilt JVM of the same name refuses the old cache in silence.
        let binary = FileTools.resolvingLinks(URL(fileURLWithPath: java.path))
        let built = FileTools.modified(of: binary).map { Int($0.timeIntervalSince1970) } ?? 0
        // Without case, as Windows names variables.
        let fromEnvironment = ["JAVA_TOOL_OPTIONS", "_JAVA_OPTIONS", "JDK_JAVA_OPTIONS"].map { name in
            environment.first { $0.key.uppercased() == name }?.value ?? ""
        }
        let identity =
            ([
                java.path, binary.path, String(built), java.version, java.options.joined(separator: " "),
                jar.standardizedFileURL.path, String(FileTools.size(of: target)), String(stamp), "heap \(heapGB)"
            ] + fromEnvironment).joined(separator: "\n")
        let key = SHA256.hex(of: Array(identity.utf8)).prefix(16)
        return directory.appendingPathComponent("\(prefix(of: jar))\(key).aot")
    }

    /// A cache read is marked used; a recording gets its folder.
    static func prepare(for plan: WarmStartPlan) {
        if let recording = plan.recording {
            Folders.ensure(recording.deletingLastPathComponent())
        } else if let cache = plan.cache, !plan.options.isEmpty {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: cache.path)
        }
    }

    static func pending(for recording: URL) -> URL {
        recording.deletingPathExtension().appendingPathExtension("new")
    }

    /// A younger one may be another build's.
    static func leftovers(keeping keep: URL?, in directory: URL = directory, now: Date = Date()) -> [URL] {
        FolderListing.contents(of: directory).filter {
            guard isOurs($0), $0.lastPathComponent != keep?.lastPathComponent,
                let touched = FileTools.modified(of: $0)
            else { return false }
            let recorded = ["aotconf", "new"].contains($0.pathExtension)
            return now.timeIntervalSince(touched) > (recorded ? recordingStaleAfter : staleAfter)
        }
    }

    static func forgetAll(for jar: URL, in directory: URL = directory) {
        let start = prefix(of: jar)
        for file in FolderListing.contents(of: directory) where isOurs(file) && file.lastPathComponent.hasPrefix(start)
        {
            FileTools.removeIfPresent(file)
        }
    }

    static func refusal(of cache: URL) -> URL {
        cache.deletingPathExtension().appendingPathExtension("refused")
    }

    static func refuse(_ plan: WarmStartPlan) {
        guard let cache = plan.cache else { return }
        try? FileTools.write(Data(), to: refusal(of: cache))
    }

    static func discard(_ plan: WarmStartPlan) {
        guard let recording = plan.recording else { return }
        FileTools.removeIfPresent(recording)
        FileTools.removeIfPresent(pending(for: recording))
    }

    private static func prefix(of jar: URL) -> String {
        "warm-\(SHA256.hex(of: Array(jar.standardizedFileURL.path.utf8)).prefix(8))-"
    }

    private static func isOurs(_ file: URL) -> Bool {
        file.lastPathComponent.hasPrefix("warm-") && ["aot", "aotconf", "new", "refused"].contains(file.pathExtension)
    }
}
