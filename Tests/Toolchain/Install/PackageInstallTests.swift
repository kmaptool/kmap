#if !os(Windows)
import XCTest

@testable import kmap

final class PackageInstallTests: InstallTestCase {
    private var calls: [String] {
        ((try? text(folder.appendingPathComponent("calls"))) ?? "").split(separator: "\n").map(String.init)
    }

    /// apt as root, with a list that does not refresh.
    private func install(
        _ privilege: Privilege = .direct,
        _ runner: ProcessRunner = ProcessRunner()
    ) throws
        -> PackageInstall
    {
        let apt = folder.appendingPathComponent("apt-get")
        try script(
            "echo \"$DEBIAN_FRONTEND $*\" >> '\(folder.path)/calls'; [ \"$1\" != update ]",
            at: apt
        )
        return PackageInstall(
            context: InstallContext(toolchain: toolchain, log: log, runner: runner),
            package: .unzip,
            manager: .apt,
            privilege: { _ in privilege },
            which: { _ in apt.path }
        )
    }

    func testAListThatDoesNotRefreshStopsNoInstall() async throws {
        try await install().run()
        XCTAssertEqual(
            calls,
            ["noninteractive update", "noninteractive install -y --no-install-recommends unzip"]
        )
        XCTAssertEqual(log.snapshot().filter { $0.severity == .warn }.count, 1)
    }

    /// Nor does the stop reach what apt has started: dpkg is to finish its package.
    func testAStopInTheRefreshEndsTheInstallAndLeavesDpkg() async throws {
        let (runner, dpkg) = (ProcessRunner(), folder.appendingPathComponent("dpkg"))
        let install = try install(.direct, runner)
        try script(
            "echo \"$1\" >> '\(folder.path)/calls'; sleep 30 & echo $! > '\(dpkg.path)'; wait",
            at: folder.appendingPathComponent("apt-get")
        )
        let work = Task { try await install.run() }
        try await eventually("dpkg") { (try? text(dpkg))?.hasSuffix("\n") == true }
        let worker = try XCTUnwrap(pid_t(text(dpkg).trimmingCharacters(in: .whitespacesAndNewlines)))
        defer { kill(worker, SIGKILL) }
        runner.cancel()
        do {
            try await work.value
            XCTFail("went on")
        } catch ProcessRunError.cancelled {}
        XCTAssertEqual(calls, ["update"])
        XCTAssertEqual(log.snapshot().filter { $0.severity == .warn }.count, 0, "a stop is no failed refresh")
        // A process that is signalled is there for a moment more.
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(kill(worker, 0), 0)
    }

    func testAPasswordIsNeverAskedFor() async throws {
        await expectFailure("sudo apt install") { try await install(.wouldAsk).run() }
        XCTAssertEqual(calls, [])
    }
}
#endif
