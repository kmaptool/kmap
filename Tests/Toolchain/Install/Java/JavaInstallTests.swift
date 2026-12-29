#if !os(Windows)
import XCTest

@testable import kmap

final class JavaInstallTests: InstallTestCase {
    private func release(_ lines: String, checksum: String? = nil) throws -> JavaRelease {
        let tree = folder.appendingPathComponent("tree-\(UUID().uuidString)")
        try script(lines, at: tree.appendingPathComponent("jdk-21/bin/java"))
        let file = folder.appendingPathComponent("OpenJDK-\(UUID().uuidString).tar.gz")
        let tar = try XCTUnwrap(ProgramSearch.which("tar"))
        XCTAssertEqual(ProcessProbe.exitCode(tar, ["-czf", file.path, "-C", tree.path, "jdk-21"]), 0)
        let served = try serve(file)
        return JavaRelease(
            name: "jdk-21",
            fileName: file.lastPathComponent,
            link: served.url,
            checksum: checksum ?? served.sha256,
            bytes: 1
        )
    }

    private var installed: String? { OwnJava.installed().flatMap { JavaProbe.runtime(at: $0.path) }?.version }

    func testAnOlderJavaIsTakenWhereTheNewestDoesNotRun() async throws {
        let broken = try release("echo 'not for this system' >&2; exit 1")
        let good = try release("echo 'openjdk version \"21.0.1\"' >&2")
        let asked = Locked<[Int]>([])
        try await JavaInstall(context: context(), features: [25, 23, 21]) { feature in
            asked.withLock { $0.append(feature) }
            switch feature {
            case 25: throw JavaInstallError.noRelease(25)
            case 23: return broken
            default: return good
            }
        }
        .run()
        XCTAssertEqual(asked.withLock { $0 }, [25, 23, 21])
        XCTAssertEqual(installed, "openjdk version \"21.0.1\"")
        XCTAssertEqual(try names(in: Paths.tools), ["jdk"])
    }

    func testAWrongChecksumKeepsTheEarlierJava() async throws {
        try script("echo 'openjdk version \"17\"' >&2", at: OwnJava.home.appendingPathComponent("jdk-17/bin/java"))
        let wrong = try release("echo 'openjdk version \"21.0.1\"' >&2", checksum: "00")
        let asked = Counter()
        await expectFailure("00") {
            try await JavaInstall(context: context(), features: [25, 21]) { _ in
                asked.increment()
                return wrong
            }
            .run()
        }
        XCTAssertEqual(asked.value, 1, "an older one is no answer to it")
        XCTAssertEqual(installed, "openjdk version \"17\"")
        XCTAssertEqual(try names(in: Paths.tools), ["jdk"])
    }

    /// After a cancellation the lookup fails with an error of its own.
    func testAStopGoesOnToNoOlderJava() async throws {
        let asked = Counter()
        let install = JavaInstall(context: context(), features: [25, 21]) { feature in
            asked.increment()
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000) }
            throw JavaInstallError.noRelease(feature)
        }
        let work = Task { try await install.run() }
        try await eventually("a lookup") { asked.value == 1 }
        work.cancel()
        do {
            try await work.value
            XCTFail("did not stop")
        } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
        XCTAssertEqual(asked.value, 1)
    }

    func testASecondInstallIsRefused() async throws {
        let other = try InstallLock.java.hold()
        await expectFailure(t("Java is being installed by another kmap process")) {
            try await JavaInstall(context: context()) { _ in throw CancellationError() }.run()
        }
        withExtendedLifetime(other) {}
    }

    func testAJavaThatDoesNotRunReplacesNone() async throws {
        try script("echo 'openjdk version \"17\"' >&2", at: OwnJava.home.appendingPathComponent("jdk-17/bin/java"))
        let broken = try release("exit 1")
        await expectFailure(t("the java in the downloaded archive does not run on this machine")) {
            try await JavaInstall(context: context(), features: [21]) { _ in broken }.run()
        }
        XCTAssertEqual(installed, "openjdk version \"17\"")
    }
}
#endif
