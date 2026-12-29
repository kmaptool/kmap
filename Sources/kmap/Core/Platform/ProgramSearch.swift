import Foundation

/// Finds programs by name as a shell does.
enum ProgramSearch {
    /// With the usual directories of a login shell added, for launchers with a minimal `PATH`.
    static func directories(
        _ environment: [String: String] = ProcessInfo.processInfo.environment,
        on platform: Platform = Platform.current
    ) -> [String] {
        let raw = environment.variable("PATH", on: platform) ?? ""
        var out = raw.split(separator: platform.listSeparator).map(String.init).filter { !$0.isEmpty }
        let systemRoot = environment.variable("SystemRoot", on: platform) ?? #"C:\Windows"#
        let fallbacks =
            platform.usesWindowsPaths
            ? [systemRoot + #"\System32"#, systemRoot]
            : ["/usr/local/bin", "/usr/bin", "/bin", "/opt/homebrew/bin"]
        for fallback in fallbacks where !out.contains(fallback) {
            out.append(fallback)
        }
        return out
    }

    /// None on Unix, where the execute bit decides, and `PATHEXT` on Windows.
    static func suffixes(
        _ environment: [String: String] = ProcessInfo.processInfo.environment,
        on platform: Platform = Platform.current
    ) -> [String] {
        guard platform.usesWindowsPaths else { return [""] }
        let raw = environment.variable("PATHEXT", on: platform) ?? ".COM;.EXE;.BAT;.CMD"
        let listed = raw.split(separator: ";").map { String($0).lowercased() }
            .filter { !$0.isEmpty }
        // The empty one is for a name with its extension.
        return [""] + listed
    }

    /// The full path, as from the command `which`.
    static func which(
        _ name: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        on platform: Platform = Platform.current,
        exists: (String) -> Bool = { FileTools.isExecutable($0) }
    ) -> String? {
        let suffixes = Self.suffixes(environment, on: platform)
        // A name that is a path is used as it is.
        if name.contains("/") || (platform.usesWindowsPaths && name.contains("\\")) {
            return suffixes.lazy.map { name + $0 }.first(where: exists)
        }
        let separator = platform.usesWindowsPaths ? "\\" : "/"
        for directory in directories(environment, on: platform) {
            let stem =
                directory.hasSuffix(separator)
                ? directory + name
                : directory + separator + name
            if let hit = suffixes.lazy.map({ stem + $0 }).first(where: exists) { return hit }
        }
        return nil
    }
}
