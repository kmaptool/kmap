import Foundation

/// The tools of the JDK a `java` belongs to.
struct JavaKit: Equatable {
    let java: String

    var javac: String { tool("javac") }
    var jar: String { tool("jar") }

    /// A folder of links can hold javac alone.
    var isWhole: Bool { FileTools.isExecutable(javac) && FileTools.isExecutable(jar) }

    static func companion(_ name: String, of java: String, on platform: Platform = Platform.current) -> String {
        let file = platform.usesWindowsPaths ? name + ".exe" : name
        // A URL has the separators of its own platform.
        let separators: Set<Character> = platform.usesWindowsPaths ? ["\\", "/"] : ["/"]
        guard let cut = java.lastIndex(where: { separators.contains($0) }) else { return file }
        return java[java.startIndex...cut] + file
    }

    /// Beside the file a link leads to: the links of Debian may lead to 2 JDKs. Beside the link
    /// where it leads to no `java`, as on Gentoo.
    private func tool(_ name: String) -> String {
        #if os(Windows)
        return Self.companion(name, of: java)
        #else
        let target = FileTools.resolvingLinks(URL(fileURLWithPath: java))
        let led = Self.companion(name, of: target.path)
        let ledToJava = target.lastPathComponent == "java"
        return FileTools.isExecutable(led) || ledToJava ? led : Self.companion(name, of: java)
        #endif
    }
}
