import Foundation

enum OwnJava {
    static var home: URL { Paths.tools.appendingPathComponent("jdk", isDirectory: true) }

    static func installed(on platform: Platform = Platform.current) -> URL? {
        java(under: home, on: platform)
    }

    /// In a version-named folder, on macOS under its `Contents/Home`.
    static func java(
        under root: URL,
        on platform: Platform = Platform.current,
        contents: (URL) -> [String] = Self.namesInDirectory,
        exists: (URL) -> Bool = { FileTools.isExecutable($0.path) }
    ) -> URL? {
        let leaf = platform.usesWindowsPaths ? "java.exe" : "java"
        let folders = [root] + contents(root).sorted().map { root.appendingPathComponent($0, isDirectory: true) }
        return folders.lazy
            .flatMap { [$0, $0.appendingPathComponent("Contents/Home", isDirectory: true)] }
            .map { $0.appendingPathComponent("bin", isDirectory: true).appendingPathComponent(leaf) }
            .first(where: exists)
    }

    private static func namesInDirectory(_ url: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
    }
}
