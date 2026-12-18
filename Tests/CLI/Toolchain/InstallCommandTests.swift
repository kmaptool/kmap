import XCTest

@testable import kmap

final class InstallCommandTests: XCTestCase {
    func testAWrongLineInstallsNothing() async {
        for (line, why) in [
            (["--x"], "unknown option for kmap install: --x"), (["java", "unzip"], "1 tool at a time, 2 given"),
            (["nosuch"], "tool not found: nosuch"), (["--download"], "--download is used only with java"),
            (["mkgmap", "--download"], "--download is used only with java")
        ] {
            var code: Int32 = 0
            let written = await CLICapture.awaiting { code = await InstallCommand(arguments: line).run() }
            XCTAssertEqual(code, CLIExit.refused, why)
            XCTAssertTrue(written.error.contains(why) && written.error.hasSuffix("try: kmap install --help\n"), why)
        }
    }

    #if !os(Windows)
    /// Java is there, so nothing else would stop the run.
    func testAnInterruptDuringTheLookAtTheToolsCancels() async throws {
        let java = try scratchFolder().appendingPathComponent("bin/java")
        try FileManager.default.createDirectory(at: java.deletingLastPathComponent(), withIntermediateDirectories: true)
        let looked = java.deletingLastPathComponent().appendingPathComponent("looked")
        try FileTools.write(
            "#!/bin/sh\ntouch '\(looked.path)'\nsleep 1\necho 'openjdk version \"21.0.1\"' >&2\n",
            to: java
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
        let home = ProcessInfo.processInfo.environment["JAVA_HOME"]
        setenv("JAVA_HOME", java.deletingLastPathComponent().deletingLastPathComponent().path, 1)
        defer { if let home { setenv("JAVA_HOME", home, 1) } else { unsetenv("JAVA_HOME") } }
        let run = Task { await InstallCommand(arguments: ["java"]).run() }
        try await eventually("the look at Java") { FileTools.exists(looked) }
        Interrupts.arrive(forcing: false)
        let code = await run.value
        XCTAssertEqual(code, CLIExit.cancelled)
    }
    #endif
}
