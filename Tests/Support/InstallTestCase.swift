#if !os(Windows)
import Foundation
import XCTest

@testable import kmap

/// An empty tools folder, scripts in place of Java, and a local server in place of the sites.
class InstallTestCase: XCTestCase {
    let settings = SettingsStore()
    let log = Log()
    private(set) var folder = URL(fileURLWithPath: "/")

    var toolchain: Toolchain { Toolchain(settings: settings) }

    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["KMAP_ROOT"] != nil, "would move real tools aside")
        try XCTSkipUnless(Archive.isAvailable && ProgramSearch.which("zip") != nil, "no zip on this machine")
        folder = try scratchFolder()
        // It has priority over a Java that is found.
        let home = ProcessInfo.processInfo.environment["JAVA_HOME"]
        unsetenv("JAVA_HOME")
        addTeardownBlock { if let home { setenv("JAVA_HOME", home, 1) } else { unsetenv("JAVA_HOME") } }
        // Other tests leave a real mkgmap there.
        let aside = Paths.root.appendingPathComponent("tools-aside-\(UUID().uuidString)")
        if FileTools.exists(Paths.tools) { try FileTools.move(Paths.tools, to: aside) }
        Folders.ensure(Paths.tools)
        Folders.ensure(Paths.locks)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.tools)
            if FileTools.exists(aside) { try FileTools.move(aside, to: Paths.tools) }
            Archive.forget()
        }
    }

    func context(sparingBuilds: Bool = true) -> InstallContext {
        InstallContext(toolchain: toolchain, log: log, runner: ProcessRunner(), sparingBuilds: sparingBuilds)
    }

    func script(_ lines: String, at url: URL) throws {
        Folders.ensure(url.deletingLastPathComponent())
        try FileTools.write("#!/bin/sh\n\(lines)\n", to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    /// Its javac keeps the arguments and copies the sources.
    @discardableResult
    func jdk(_ version: String = "21.0.1", in name: String = "jdk", compiler: Bool = true) throws -> URL {
        let bin = folder.appendingPathComponent("\(name)/bin")
        let java = bin.appendingPathComponent("java")
        try script(
            """
            case "$*" in *--version) echo 'Mkgmap version 7' ;; *) echo 'openjdk version "\(version)"' >&2 ;; esac
            """,
            at: java
        )
        if compiler {
            try script(
                """
                echo "$@" > '\(folder.path)/javac'
                while [ "$1" != -d ]; do shift; done
                mkdir -p "$2/uk"; D="$2"; shift 2; cp "$@" "$D/uk"
                """,
                at: bin.appendingPathComponent("javac")
            )
            // [-J...] uf JAR -C FOLDER uk -C FOLDER MARKER
            try script(
                """
                echo "$@" > '\(folder.path)/jar'
                while [ "$1" != uf ]; do shift; done
                cd "$4" && zip -qr "$2" "$5" "$8"
                """,
                at: bin.appendingPathComponent("jar")
            )
        }
        return java
    }

    func useJava(_ java: URL) { settings.overrideForRun { $0.javaBinary = java.path } }

    @discardableResult
    func zip(_ files: [String: String], to url: URL) throws -> URL {
        let tree = folder.appendingPathComponent("tree-\(UUID().uuidString)")
        for (name, text) in files {
            let file = tree.appendingPathComponent(name)
            Folders.ensure(file.deletingLastPathComponent())
            try FileTools.write(text, to: file)
        }
        Folders.ensure(url.deletingLastPathComponent())
        let zip = try XCTUnwrap(ProgramSearch.which("zip"))
        XCTAssertEqual(ProcessProbe.exitCode("/bin/sh", ["-c", "cd '\(tree.path)' && '\(zip)' -qr '\(url.path)' ."]), 0)
        return url
    }

    /// Of release 7, with a library.
    @discardableResult
    func stock(in home: URL = MkgmapRelease.folder) throws -> URL {
        let jar = home.appendingPathComponent(MkgmapRelease.jarName)
        try zip(["mkgmap-version.properties": "svn.version: 7\n"], to: jar)
        Folders.ensure(MkgmapJar.libraries(beside: jar))
        try FileTools.write("library", to: MkgmapJar.libraries(beside: jar).appendingPathComponent("a.jar"))
        return jar
    }

    @discardableResult
    func patched(_ marker: String) throws -> URL {
        try zip([PatchMarker.name: marker], to: MkgmapPatch.jar)
    }

    func serve(_ file: URL) throws -> PinnedDownload {
        let data = try Data(contentsOf: file)
        let server = try LoopbackServer { .serving(data, to: $0) }
        addTeardownBlock { server.stop() }
        return PinnedDownload(url: server.url("/" + file.lastPathComponent), sha256: SHA256.hex(of: Array(data)))
    }

    func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    func expectFailure(_ words: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("did not fail")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(words), error.localizedDescription)
        }
    }
}
#endif
