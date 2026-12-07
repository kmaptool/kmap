import XCTest

@testable import kmap

final class JavaWarmStartTests: WarmStartTestCase {
    func testAnOlderJavaIsGivenNoOptionItWouldRefuse() {
        let older = java(#"openjdk version "21.0.4""#)
        let plan = JavaWarmStart.plan(java: older, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertEqual(plan, WarmStartPlan())
        XCTAssertEqual(
            JavaWarmStart.plan(java: java("unknown"), jar: jar, heapGB: 8, recording: true, in: caches),
            WarmStartPlan()
        )
    }

    func testTheFirstCompileRecordsAndTheNextReads() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let first = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        WarmStartFiles.prepare(for: first)
        let recording = try XCTUnwrap(first.recording), cache = try XCTUnwrap(first.cache)
        XCTAssertTrue(first.options.contains("-XX:AOTMode=record"))
        XCTAssertTrue(first.options.contains("-XX:AOTConfiguration=\(recording.path)"))
        XCTAssertFalse(first.options.contains { $0.hasPrefix("-XX:AOTCache=") })

        // Such a run reads a cache and never records one.
        let beside = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: false, in: caches)
        XCTAssertTrue(beside.options.isEmpty)
        XCTAssertNil(beside.recording)

        let pending = WarmStartFiles.pending(for: recording)
        let assembly = try XCTUnwrap(JavaWarmStart.assembly(first, jar: jar, heapGB: 8))
        XCTAssertTrue(assembly.contains("-XX:AOTMode=create"))
        XCTAssertTrue(assembly.contains("-XX:AOTCache=\(pending.path)"))
        XCTAssertEqual(Array(assembly.suffix(2)), ["-cp", jar.path])
        // A cache made under another heap is refused.
        XCTAssertTrue(assembly.contains("-Xmx8g"))
        XCTAssertTrue(try XCTUnwrap(JavaWarmStart.assembly(first, jar: jar, heapGB: 40)).contains("-Xmx40g"))

        try FileTools.write(Data("cache".utf8), to: cache)
        let next = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertNil(next.recording)
        XCTAssertTrue(next.options.contains("-XX:AOTCache=\(cache.path)"))
        XCTAssertEqual(JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: false, in: caches), next)
    }

    func testTwoBuildsRecordingAtOnceWriteFilesOfTheirOwn() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let one = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        let other = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertEqual(one.cache, other.cache, "the same cache in the end")
        XCTAssertNotEqual(one.recording, other.recording)
        XCTAssertNotEqual(
            WarmStartFiles.pending(for: try XCTUnwrap(one.recording)),
            WarmStartFiles.pending(for: try XCTUnwrap(other.recording))
        )
    }

    func testOpenJ9IsGivenNoHotSpotOption() {
        var j9 = java(#"openjdk version "25.0.1""#)
        j9.isOpenJ9 = true
        XCTAssertEqual(
            JavaWarmStart.plan(java: j9, jar: jar, heapGB: 8, recording: true, in: caches),
            WarmStartPlan()
        )
    }

    func testAJVMThatFailedToRecordIsNotAskedAgainUntilTheMarkGoesStale() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let first = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertNotNil(first.recording)
        WarmStartFiles.prepare(for: first)
        WarmStartFiles.refuse(first)
        let next = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertTrue(next.options.isEmpty, "a cold compile")
        XCTAssertNil(next.recording)
        let later = Date().addingTimeInterval(WarmStartFiles.staleAfter + 60)
        let mark = WarmStartFiles.refusal(of: try XCTUnwrap(first.cache))
        let stale = WarmStartFiles.leftovers(keeping: first.cache, in: caches, now: later).map(\.lastPathComponent)
        XCTAssertTrue(stale.contains(mark.lastPathComponent), "\(stale)")
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-WarmStartFiles.staleAfter - 60)],
            ofItemAtPath: mark.path
        )
        let again = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertNotNil(again.recording)
    }

    func testAProbeRecordsAsTheCompileWouldIntoAFileOfItsOwn() throws {
        let plan = JavaWarmStart.plan(
            java: java(#"openjdk version "25.0.1""#),
            jar: jar,
            heapGB: 8,
            recording: true,
            in: caches
        )
        let recording = try XCTUnwrap(plan.recording)
        let probe = try XCTUnwrap(JavaWarmStart.probe(plan, jar: jar, heapGB: 8))
        XCTAssertNotEqual(probe.recording, recording)
        XCTAssertTrue(probe.options.contains("-XX:AOTMode=record"))
        XCTAssertTrue(probe.options.contains("-XX:AOTConfiguration=\(probe.recording.path)"))
        XCTAssertFalse(probe.options.contains("-XX:AOTConfiguration=\(recording.path)"))
        XCTAssertEqual(Array(probe.options.suffix(4)), ["-Xmx8g", "-jar", jar.path, "--version"])
        XCTAssertNil(
            JavaWarmStart.probe(WarmStartPlan(), jar: jar, heapGB: 8),
            "nothing to probe when not recording"
        )
    }

    func testACacheMadeMeanwhileIsReadDespiteARefusal() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let first = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        WarmStartFiles.prepare(for: first)
        WarmStartFiles.refuse(first)
        try FileTools.write(Data("cache".utf8), to: try XCTUnwrap(first.cache))
        let next = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        XCTAssertTrue(next.options.contains("-XX:AOTCache=\(try XCTUnwrap(first.cache).path)"))
    }

    func testTheRecordingJVMsOwnLineIsNotMkgmaps() {
        XCTAssertTrue(JavaWarmStart.isOwnRemark(" AOTConfiguration recorded: /tmp/warm.aotconf"))
        XCTAssertFalse(JavaWarmStart.isOwnRemark("SEVERE (MapSplitter): RGN section too big"))
    }
}
