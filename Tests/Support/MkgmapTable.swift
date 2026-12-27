import XCTest

@testable import kmap

/// The answers of the encoder of mkgmap to a Java class, for the tables made from it.
struct MkgmapTable {
    /// The version whose Unicode the answers have.
    let java: Int
    let lines: [Substring]
    private let name: String

    /// Skips the test without a JDK, or with one that has an older Unicode than the table.
    init(class name: String, source: String, java wanted: Int) throws {
        #if os(Windows)
        throw XCTSkip("the generator runs through a Unix class path")
        #else
        let jar = Paths.defaultRoot().appendingPathComponent("tools/mkgmap/mkgmap.jar")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: jar.path), "no mkgmap.jar on this machine")
        guard let kit = Toolchain(settings: SettingsStore()).findJavaKit() else {
            throw XCTSkip("no JDK on this machine")
        }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("table-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let file = work.appendingPathComponent(name + ".java")
        try FileTools.write(source, to: file)
        let runtime = URL(fileURLWithPath: kit.path)
        // javac is a JVM too.
        _ = try Self.run(
            runtime.deletingLastPathComponent().appendingPathComponent("javac"),
            kit.toolOptions + ["-nowarn", "-cp", jar.path, "-d", work.path, file.path]
        )
        let listed = try Self.run(
            runtime,
            kit.options + ["-Dstdout.encoding=UTF-8", "-cp", jar.path + ":" + work.path, name]
        )
        let version = try Self.run(runtime, ["-XshowSettings:properties", "-version"], errors: true)
        java =
            version.split(separator: "\n").firstResult { line in
                line.contains("java.specification.version =")
                    ? line.split(separator: " ").last.flatMap { Int($0) } : nil
            } ?? 0
        try XCTSkipIf(java < wanted, "Java \(java) has an older Unicode than the table")
        self.name = name
        lines = listed.split(separator: "\n")
        #endif
    }

    /// Writes the table to the folder KMAP_WRITE_TABLES, where it is set.
    func write(_ swift: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["KMAP_WRITE_TABLES"] else { return }
        try FileTools.write(swift, to: URL(fileURLWithPath: folder).appendingPathComponent("Mkgmap\(name).swift"))
    }

    private static func run(_ tool: URL, _ arguments: [String], errors: Bool = false) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = errors ? FileHandle.nullDevice : pipe
        process.standardError = errors ? pipe : FileHandle.nullDevice
        try process.run()
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        // There is a JDK, so this is a failure, not a skip.
        guard process.terminationStatus == 0 else { throw GeneratorFailed(tool: tool.path) }
        return out
    }
}
