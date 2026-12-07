import Foundation

/// The JVM options that record and read mkgmap's ahead-of-time cache. An earlier Java does not
/// start on them; a damaged cache the JVM passes over.
enum JavaWarmStart {
    /// The first to keep method profiles.
    static let leastMajor = 25

    /// Or the JVM's remarks mix with mkgmap's output.
    private static let quiet = ["-Xlog:aot=off", "-Xlog:cds=off"]

    static func plan(
        java: JavaRuntime,
        jar: URL,
        heapGB: Int,
        recording: Bool,
        in directory: URL = WarmStartFiles.directory
    ) -> WarmStartPlan {
        // OpenJ9 may refuse to start on these options.
        guard let major = java.major, major >= leastMajor, !java.isOpenJ9 else { return WarmStartPlan() }
        let cache = WarmStartFiles.cacheFile(java: java, jar: jar, heapGB: heapGB, in: directory)
        if FileTools.exists(cache) {
            return WarmStartPlan(options: quiet + ["-XX:AOTCache=\(cache.path)"], cache: cache)
        }
        // A JVM that failed to record is not asked again until the mark goes stale.
        if let refused = FileTools.modified(of: WarmStartFiles.refusal(of: cache)),
            Date().timeIntervalSince(refused) <= WarmStartFiles.staleAfter
        {
            return WarmStartPlan(cache: cache)
        }
        guard recording else { return WarmStartPlan(cache: cache) }
        let run = UUID().uuidString.prefix(8).lowercased()
        let record = directory.appendingPathComponent(
            "\(cache.deletingPathExtension().lastPathComponent)-\(run).aotconf"
        )
        return WarmStartPlan(
            options: quiet + ["-XX:AOTMode=record", "-XX:AOTConfiguration=\(record.path)"],
            recording: record,
            cache: cache
        )
    }

    /// With the compile's heap: a cache assembled under another is refused.
    static func assembly(_ plan: WarmStartPlan, jar: URL, heapGB: Int) -> [String]? {
        guard let recording = plan.recording else { return nil }
        return quiet + [
            "-Xmx\(heapGB)g", "-XX:AOTMode=create", "-XX:AOTConfiguration=\(recording.path)",
            "-XX:AOTCache=\(WarmStartFiles.pending(for: recording).path)", "-cp", jar.path
        ]
    }

    /// Asks mkgmap its version while recording: shows at once whether this JVM records.
    static func probe(_ plan: WarmStartPlan, jar: URL, heapGB: Int) -> (options: [String], recording: URL)? {
        guard let recording = plan.recording else { return nil }
        let trial = recording.deletingPathExtension().appendingPathExtension("trial.aotconf")
        let options = plan.options.map {
            $0 == "-XX:AOTConfiguration=\(recording.path)" ? "-XX:AOTConfiguration=\(trial.path)" : $0
        }
        return (options + ["-Xmx\(heapGB)g", "-jar", jar.path, "--version"], trial)
    }

    static func isOwnRemark(_ line: String) -> Bool {
        line.contains("AOTConfiguration recorded")
    }
}
