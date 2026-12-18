#if !os(Windows)
import XCTest

@testable import kmap

final class ToolCheckSettingsTests: InstallTestCase {
    private func check() async throws -> [String] {
        let build = PipelineFixture.context(PipelineFixture.recipe(), settings: settings)
        try await ToolCheck(context: build).run()
        return build.log.snapshot().filter { $0.severity == .warn }.map(\.text)
    }

    func testWhatTheSettingsNameAndDoesNotWorkIsInTheLog() async throws {
        useJava(try jdk())
        try stock()
        let fine = try await check()
        XCTAssertEqual(fine, [])
        settings.overrideForRun { $0.mkgmapJar = "/nowhere/mkgmap.jar" }
        let warned = try await check()
        XCTAssertEqual(warned.count, 1)
        XCTAssertTrue(warned.first?.contains("/nowhere/mkgmap.jar") == true, "\(warned)")
    }

    func testAJavaThatDoesNotWorkIsInTheLogToo() async throws {
        let java = try jdk()
        setenv("JAVA_HOME", java.deletingLastPathComponent().deletingLastPathComponent().path, 1)
        settings.overrideForRun { $0.javaBinary = "/nowhere/java" }
        try stock()
        let warned = try await check()
        XCTAssertEqual(warned.count, 1)
        XCTAssertTrue(warned.first?.contains("/nowhere/java") == true, "\(warned)")
    }
}
#endif
