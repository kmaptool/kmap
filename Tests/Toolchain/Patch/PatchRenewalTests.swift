#if !os(Windows)
import XCTest

@testable import kmap

final class PatchRenewalTests: InstallTestCase {
    private struct Failed: Error {}

    private var fresh = URL(fileURLWithPath: "/")

    /// What a build of the patch leaves.
    private var place: @Sendable () throws -> Void {
        let fresh = fresh
        return {
            FileTools.removeIfPresent(MkgmapPatch.jar)
            try FileTools.copy(fresh, to: MkgmapPatch.jar)
        }
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        useJava(try jdk())
        try stock()
        try patched("patch-version: 1\n")
        fresh = try zip(
            [PatchMarker.name: PatchMarker.text(revision: "7", release: 21)],
            to: folder.appendingPathComponent("fresh.jar")
        )
    }

    func testAStalePatchIsBuiltOnceForAllCallersUnderABuild() async throws {
        let (builds, place) = (Counter(), place)
        let renewal = PatchRenewal { context in
            XCTAssertFalse(context.sparingBuilds)
            XCTAssertNil(HeldLock(trying: ToolSwap.inUseLock), "no install replaces Java meanwhile")
            builds.increment()
            try await Task.sleep(nanoseconds: 200_000_000)
            try place()
        }
        let build = HeldLock(trying: ToolSwap.inUseLock, shared: true)
        async let one = renewal.run(toolchain, log: log)
        async let other = renewal.run(toolchain, log: log)
        let answers = await [one, other]
        withExtendedLifetime(build) {}
        XCTAssertEqual(answers, [true, true])
        XCTAssertEqual(builds.value, 1)
    }

    func testACurrentPatchAndAStockJarAreLeftAlone() async throws {
        let renewal = PatchRenewal { _ in XCTFail("built") }
        FileTools.removeIfPresent(MkgmapPatch.jar)
        let without = await renewal.run(toolchain, log: log)
        XCTAssertFalse(without)
        try patched(PatchMarker.text(revision: "7", release: 21))
        let current = await renewal.run(toolchain, log: log)
        XCTAssertTrue(current)
    }

    func testAFailedRebuildIsNotTriedAgain() async throws {
        let builds = Counter()
        let renewal = PatchRenewal { _ in
            builds.increment()
            throw Failed()
        }
        for _ in 0..<2 {
            let renewed = await renewal.run(toolchain, log: log)
            XCTAssertFalse(renewed)
        }
        XCTAssertEqual(builds.value, 1)
        XCTAssertNotNil(renewal.failure)
        XCTAssertEqual(log.snapshot().filter { $0.severity == .warn }.count, 2, "each build has the reason in its log")
    }

    func testTheLastCallerStopsTheRebuildAndTheNextStartsAnother() async throws {
        let (builds, stops, place) = (Counter(), Counter(), place)
        let renewal = PatchRenewal { _ in
            builds.increment()
            guard builds.value == 1 else { return try place() }
            do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch {
                stops.increment()
                throw error
            }
        }
        let (toolchain, log) = (toolchain, log)
        let caller = Task { await renewal.run(toolchain, log: log) }
        try await eventually("a rebuild") { builds.value == 1 }
        caller.cancel()
        let stopped = await caller.value
        XCTAssertFalse(stopped)
        let next = await renewal.run(toolchain, log: log)
        XCTAssertTrue(next, "a stop is no failure")
        XCTAssertNil(renewal.failure)
        XCTAssertEqual([builds.value, stops.value], [2, 1])
    }

    /// What the rebuild leaves goes before the program may end.
    func testTheLastCallerWaitsForTheStoppedRebuild() async throws {
        let (started, ended) = (Locked(false), Locked(false))
        let renewal = PatchRenewal { _ in
            started.withLock { $0 = true }
            do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch {
                await Task.detached { try? await Task.sleep(nanoseconds: 300_000_000) }.value
                ended.withLock { $0 = true }
                throw error
            }
        }
        let (toolchain, log) = (toolchain, log)
        let caller = Task { await renewal.run(toolchain, log: log) }
        try await eventually("a rebuild") { started.withLock { $0 } }
        caller.cancel()
        _ = await caller.value
        XCTAssertTrue(ended.withLock { $0 })
    }

    func testWhatAnotherKmapHasBuiltIsNotBuiltAgain() async throws {
        // Too new for this Java: it has been passed over.
        try patched(PatchMarker.text(revision: "7", release: 25))
        let renewal = PatchRenewal { _ in XCTFail("built") }
        let other = Locked<HeldLock?>(try InstallLock.mkgmap.hold())
        let (toolchain, log) = (toolchain, log)
        // So that the first look of the renewal takes no time.
        XCTAssertTrue(toolchain.patchIsStale)
        let caller = Task { await renewal.run(toolchain, log: log) }
        try await Task.sleep(nanoseconds: 500_000_000)
        try patched(PatchMarker.text(revision: "7", release: 21))
        other.withLock { $0 = nil }
        let renewed = await caller.value
        XCTAssertTrue(renewed)
    }

    /// Both use the same folder.
    func testARebuildWaitsForTheStoppedOne() async throws {
        let (atWork, most) = (Locked(0), Locked(0))
        let renewal = PatchRenewal { _ in
            let now = atWork.withLock {
                $0 += 1; return $0
            }
            most.withLock { $0 = max($0, now) }
            // It takes a while to stop.
            await Task.detached { try? await Task.sleep(nanoseconds: 300_000_000) }.value
            atWork.withLock { $0 -= 1 }
            try Task.checkCancellation()
        }
        let (toolchain, log) = (toolchain, log)
        let first = Task { await renewal.run(toolchain, log: log) }
        try await eventually("a rebuild") { atWork.withLock { $0 } == 1 }
        first.cancel()
        _ = await first.value
        _ = await renewal.run(toolchain, log: log)
        XCTAssertEqual(most.withLock { $0 }, 1)
    }

    /// As a build that has joined the rebuild of the interface.
    func testAStoppedCallerLeavesTheRebuildToTheOthers() async throws {
        let (builds, place) = (Counter(), place)
        let renewal = PatchRenewal { _ in
            builds.increment()
            try await Task.sleep(nanoseconds: 400_000_000)
            try place()
        }
        let (toolchain, log) = (toolchain, log)
        let first = Task { await renewal.run(toolchain, log: log) }
        try await eventually("a rebuild") { builds.value == 1 }
        let second = Task { await renewal.run(toolchain, log: log) }
        try await Task.sleep(nanoseconds: 100_000_000)
        first.cancel()
        let answers = await [first.value, second.value]
        XCTAssertEqual(answers, [false, true])
        XCTAssertEqual(builds.value, 1)
    }

    /// Too new for this Java, the old one has been passed over for the stock jar.
    func testTheNewPatchIsInUseAtOnce() async throws {
        try patched(PatchMarker.text(revision: "7", release: 25))
        XCTAssertFalse(toolchain.mkgmapIsPatched)
        let toolchain = toolchain
        XCTAssertEqual(toolchain.findMkgmap()?.url, MkgmapRelease.jar)
        let place = place
        let renewed = await PatchRenewal { _ in try place() }.run(toolchain, log: log)
        XCTAssertTrue(renewed)
        XCTAssertTrue(toolchain.mkgmapIsPatched)
    }

    func testAPatchBuiltByHandEndsTheFailure() async throws {
        let renewal = PatchRenewal { _ in throw Failed() }
        await renewal.run(toolchain, log: log)
        XCTAssertNotNil(renewal.failure)
        renewal.forgetFailure()
        XCTAssertNil(renewal.failure)
    }
}
#endif
