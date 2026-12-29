import XCTest

@testable import kmap

final class OwnJavaTests: XCTestCase {
    private func tree(
        _ folders: [String],
        executable: Set<String>
    ) -> (contents: (URL) -> [String], exists: (URL) -> Bool) {
        (
            { url in url.path.hasSuffix("/jdk") ? folders : [] },
            { url in executable.contains(url.path) }
        )
    }

    func testTheJdkUnpacksIntoAVersionNamedFolder() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(["jdk-21.0.1+12"], executable: ["/tools/jdk/jdk-21.0.1+12/bin/java"])
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .linux,
                contents: machine.contents,
                exists: machine.exists
            )?.path,
            "/tools/jdk/jdk-21.0.1+12/bin/java"
        )
    }

    func testOnAMacTheRuntimeSitsInsideTheBundle() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(
            ["jdk-21.0.1+12"],
            executable: ["/tools/jdk/jdk-21.0.1+12/Contents/Home/bin/java"]
        )
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .macOS,
                contents: machine.contents,
                exists: machine.exists
            )?.path,
            "/tools/jdk/jdk-21.0.1+12/Contents/Home/bin/java"
        )
    }

    func testOnWindowsItIsJavaExe() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(
            ["jdk-21.0.1+12"],
            executable: ["/tools/jdk/jdk-21.0.1+12/bin/java.exe"]
        )
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .windows,
                contents: machine.contents,
                exists: machine.exists
            )?
            .lastPathComponent,
            "java.exe"
        )
    }

    func testAnArchiveWithNoJavaInsideAnswersNothing() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(["docs"], executable: [])
        XCTAssertNil(
            OwnJava.java(
                under: root,
                on: .linux,
                contents: machine.contents,
                exists: machine.exists
            )
        )
    }

    private var work: URL!

    override func setUpWithError() throws {
        work = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-jdk-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: work)
    }

    /// A script that prints a `-version` line, packed as by Adoptium.
    private func makeTarball(layout: String) throws -> URL {
        #if os(Windows)
        throw XCTSkip("built with tar, which is spelled differently here")
        #else
        let tree = work.appendingPathComponent("tree", isDirectory: true)
        let bin = tree.appendingPathComponent(layout, isDirectory: true)
            .appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let java = bin.appendingPathComponent("java")
        try FileTools.write("#!/bin/sh\necho 'openjdk version \"21.0.1\" 2026-01-01' 1>&2\n", to: java)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: java.path
        )

        let tarball = work.appendingPathComponent("jdk.tar.gz")
        let tar = Process()
        tar.executableURL = try tarProgram()
        tar.arguments = ["-czf", tarball.path, "-C", tree.path, layout]
        try tar.run()
        waitForExit(tar)
        try XCTSkipUnless(tar.terminationStatus == 0, "tar could not pack the fixture")
        return tarball
        #endif
    }

    private func tarProgram() throws -> URL {
        let found = ProgramSearch.which("tar")
        return URL(fileURLWithPath: try XCTUnwrap(found, "no tar on this machine"))
    }

    private func unpack(_ tarball: URL) throws -> URL {
        let into = work.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
        let archive = try XCTUnwrap(Archive.found(.tarGzip), "this machine has no tar")
        let command = archive.unpack(tarball, into: into)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.arguments
        try process.run()
        waitForExit(process)
        XCTAssertEqual(process.terminationStatus, 0, "unpacking failed")
        return into
    }

    func testATarballUnpacksAndTheJavaInsideIsFoundAndRuns() throws {
        let root = try unpack(try makeTarball(layout: "jdk-21.0.1+12"))
        let java = try XCTUnwrap(OwnJava.java(under: root, on: .linux))
        XCTAssertEqual(java.lastPathComponent, "java")
        let output = try XCTUnwrap(ProcessProbe.capture(java.path, ["-version"]))
        XCTAssertTrue(output.lowercased().contains("version"), output)
    }

    func testTheMacBundleLayoutIsFoundToo() throws {
        let root = try unpack(try makeTarball(layout: "jdk-21.0.1+12/Contents/Home"))
        XCTAssertNotNil(OwnJava.java(under: root, on: .macOS))
    }

    func testAnArchiveOfSomethingElseIsRefusedRatherThanInstalled() throws {
        let tree = work.appendingPathComponent("other", isDirectory: true)
        try FileManager.default.createDirectory(
            at: tree.appendingPathComponent("docs"),
            withIntermediateDirectories: true
        )
        try "read me".write(
            to: tree.appendingPathComponent("docs/README"),
            atomically: true,
            encoding: .utf8
        )
        let tarball = work.appendingPathComponent("other.tar.gz")
        let tar = Process()
        tar.executableURL = try tarProgram()
        tar.arguments = ["-czf", tarball.path, "-C", tree.path, "docs"]
        try tar.run()
        waitForExit(tar)
        let root = try unpack(tarball)
        XCTAssertNil(OwnJava.java(under: root, on: .linux))
    }
}
