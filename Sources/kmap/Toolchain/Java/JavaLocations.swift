import Foundation

/// By the data of the machine in the parameters.
enum JavaLocations {
    /// Most preferred first.
    static func all(
        on platform: Platform = Platform.current,
        configured: String = "",
        environment: [String: String] = ProcessInfo.processInfo.environment,
        which: (String, [String: String]) -> String? = { ProgramSearch.which($0, environment: $1) },
        contents: (String) -> [String] = Self.contentsOfDirectory,
        ownJava: (Platform) -> String? = { OwnJava.installed(on: $0)?.path },
        macJavaHome: () -> String? = Self.macJavaHome
    ) -> [String] {
        var out = named(on: platform, configured: configured, environment: environment)
        if platform == .macOS, let home = macJavaHome() { out.append(java(under: home, on: platform)) }
        if let onPath = which("java", environment) { out.append(onPath) }
        if let own = ownJava(platform) { out.append(own) }

        switch platform {
        case .macOS, .linux, .wsl:
            out += [
                "/opt/homebrew/opt/openjdk/bin/java",
                "/usr/local/opt/openjdk/bin/java",
                "/opt/homebrew/bin/java",
                "/usr/lib/jvm/default-java/bin/java",
                "/usr/bin/java"
            ]
        case .windows:
            for vendor in windowsVendors(environment) {
                out += jdkFolders(in: vendor, contents: contents).map { java(under: vendor + #"\"# + $0, on: platform) }
            }
        }
        return out
    }

    /// Of the settings and of JAVA_HOME.
    static func named(
        on platform: Platform = Platform.current,
        configured: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        var out = configured.isEmpty ? [] : [configured]
        if let home = environment.variable("JAVA_HOME", on: platform), !home.isEmpty {
            out.append(java(under: home, on: platform))
        }
        return out
    }

    /// By the numbers: as text `jdk-9` comes after `jdk-21`.
    static func newer(_ one: String, than other: String) -> Bool {
        let left = numbers(in: one), right = numbers(in: other)
        for (a, b) in zip(left, right) where a != b { return a > b }
        if left.count != right.count { return left.count > right.count }
        return one > other
    }

    private static func java(under home: String, on platform: Platform) -> String {
        guard platform.usesWindowsPaths else { return home + "/bin/java" }
        let trimmed = home.hasSuffix(#"\"#) ? String(home.dropLast()) : home
        return trimmed + #"\bin\java.exe"#
    }

    /// Each has a folder per JDK version.
    private static func windowsVendors(_ environment: [String: String]) -> [String] {
        let programFiles = environment.variable("ProgramFiles", on: .windows) ?? #"C:\Program Files"#
        var out = [
            // Where winget installs.
            programFiles + #"\Microsoft"#,
            programFiles + #"\Eclipse Adoptium"#,
            programFiles + #"\Java"#,
            programFiles + #"\Amazon Corretto"#,
            programFiles + #"\Zulu"#
        ]
        // Without administrator rights.
        if let local = environment.variable("LOCALAPPDATA", on: .windows), !local.isEmpty {
            out.append(local + #"\Programs\Eclipse Adoptium"#)
            out.append(local + #"\Programs\Microsoft"#)
        }
        return out
    }

    /// Newest first.
    private static func jdkFolders(in parent: String, contents: (String) -> [String]) -> [String] {
        contents(parent)
            .filter { name in ["jdk", "jre", "zulu"].contains { name.lowercased().hasPrefix($0) } }
            .sorted { newer($0, than: $1) }
    }

    private static func numbers(in name: String) -> [Int] {
        name.split { !$0.isNumber }.compactMap { Int($0) }
    }

    private static func contentsOfDirectory(_ path: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
    }

    private static func macJavaHome() -> String? {
        guard
            let home = ProcessProbe.capture("/usr/libexec/java_home", [])?
                .trimmingCharacters(in: .whitespacesAndNewlines),
            !home.isEmpty, !home.lowercased().contains("unable to")
        else { return nil }
        return home
    }
}
