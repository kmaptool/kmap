import XCTest

@testable import kmap

final class WarmStartFilesTests: WarmStartTestCase {
    func testANewJarANewJavaOrAnotherHeapNamesANewCache() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let name = WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches)
        XCTAssertEqual(name, WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches))
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 2, in: caches))
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 40, in: caches))
        let newer = java(#"openjdk version "26""#)
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: newer, jar: jar, heapGB: 8, in: caches))
        try FileTools.write(Data("a rebuilt jar".utf8), to: jar)
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches))
    }

    func testLeftoversAreTheOtherCachesAndRecordingsGoneStale() throws {
        Folders.ensure(caches)
        let keep = caches.appendingPathComponent("warm-1111.aot")
        for name in ["warm-1111.aot", "warm-2222.aot", "warm-2222-ab12.aotconf", "warm-3333-cd34.new", "notes.txt"] {
            try FileTools.write(Data(), to: caches.appendingPathComponent(name))
        }
        // They may be of another build.
        XCTAssertEqual(WarmStartFiles.leftovers(keeping: keep, in: caches), [])
        let later = Date().addingTimeInterval(WarmStartFiles.staleAfter + 60)
        let found = WarmStartFiles.leftovers(keeping: keep, in: caches, now: later).map(\.lastPathComponent).sorted()
        XCTAssertEqual(found, ["warm-2222-ab12.aotconf", "warm-2222.aot", "warm-3333-cd34.new"])
    }

    func testAReplacedJarTakesItsOwnCachesWithItAndNoOthers() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let other = folder.appendingPathComponent("elsewhere/mkgmap.jar")
        Folders.ensure(other.deletingLastPathComponent())
        try FileTools.write(Data("other".utf8), to: other)
        let plan = JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: true, in: caches)
        WarmStartFiles.prepare(for: plan)
        let mine = try XCTUnwrap(plan.recording)
        let theirs = WarmStartFiles.cacheFile(java: runtime, jar: other, heapGB: 8, in: caches)
        for file in [mine, WarmStartFiles.pending(for: mine), theirs] { try FileTools.write(Data(), to: file) }
        try FileTools.write(Data(), to: caches.appendingPathComponent("warm.txt"))
        WarmStartFiles.forgetAll(for: jar, in: caches)
        let left = FolderListing.contents(of: caches).map(\.lastPathComponent).sorted()
        XCTAssertEqual(left, [theirs.lastPathComponent, "warm.txt"].sorted())
    }

    func testTheCachesStayInKmapsFolderWhereverTheJarIs() {
        // The folder of a jar may be read-only.
        let runtime = java(#"openjdk version "25.0.1""#)
        let shared = URL(fileURLWithPath: "/usr/share/mkgmap/mkgmap.jar")
        let plan = JavaWarmStart.plan(java: runtime, jar: shared, heapGB: 8, recording: true)
        XCTAssertEqual(
            plan.cache?.deletingLastPathComponent().standardizedFileURL,
            WarmStartFiles.directory.standardizedFileURL
        )
        XCTAssertEqual(
            plan.recording?.deletingLastPathComponent().standardizedFileURL,
            WarmStartFiles.directory.standardizedFileURL
        )
        WarmStartFiles.discard(plan)
    }

    func testTheJVMsOptionsAndTheJarsPathNameTheCacheToo() throws {
        let plain = java(#"openjdk version "25.0.1""#)
        let rescued = JavaRuntime(
            path: plain.path,
            version: plain.version,
            options: ["-XX:-UseCompressedClassPointers"]
        )
        let name = WarmStartFiles.cacheFile(java: plain, jar: jar, heapGB: 8, in: caches)
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: rescued, jar: jar, heapGB: 8, in: caches))
        let copy = folder.appendingPathComponent("copy/mkgmap-patched.jar")
        Folders.ensure(copy.deletingLastPathComponent())
        try FileManager.default.copyItem(at: jar, to: copy)
        try FileManager.default.setAttributes(
            [.modificationDate: try XCTUnwrap(FileTools.modified(of: jar))],
            ofItemAtPath: copy.path
        )
        XCTAssertNotEqual(name, WarmStartFiles.cacheFile(java: plain, jar: copy, heapGB: 8, in: caches))
    }

    func testAJVMRebuiltUnderTheSameNameAndVersionGetsACacheOfItsOwn() throws {
        // The change is in the target of the link.
        let binary = folder.appendingPathComponent("java-25.0.1")
        try FileTools.write(Data("jvm".utf8), to: binary)
        let link = folder.appendingPathComponent("java")
        try makeLink(link, to: binary)
        let runtime = JavaRuntime(path: link.path, version: #"openjdk version "25.0.1""#, options: [])
        let before = WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-3600)],
            ofItemAtPath: binary.path
        )
        XCTAssertNotEqual(WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches), before)
    }

    func testAJarReplacedBehindALinkGetsACacheOfItsOwn() throws {
        let linked = folder.appendingPathComponent("mkgmap-link.jar")
        try makeLink(linked, to: jar)
        let runtime = java(#"openjdk version "25.0.1""#)
        let before = WarmStartFiles.cacheFile(java: runtime, jar: linked, heapGB: 8, in: caches)
        try FileTools.write(Data("a newer mkgmap".utf8), to: jar)
        XCTAssertNotEqual(WarmStartFiles.cacheFile(java: runtime, jar: linked, heapGB: 8, in: caches), before)
    }

    func testARecordingGoesStaleSoonerThanACache() throws {
        // A JVM writes its recording only on exit.
        Folders.ensure(caches)
        for name in ["warm-a-1111.aotconf", "warm-a-1111.new", "warm-b.aot", "warm-b.refused"] {
            try FileTools.write(Data(), to: caches.appendingPathComponent(name))
        }
        let hours2 = Date().addingTimeInterval(2 * WarmStartFiles.recordingStaleAfter)
        let found = WarmStartFiles.leftovers(keeping: nil, in: caches, now: hours2).map(\.lastPathComponent).sorted()
        XCTAssertEqual(found, ["warm-a-1111.aotconf", "warm-a-1111.new"])
    }

    func testTheJVMsOptionsFromTheEnvironmentNameTheCacheWhateverTheirCase() {
        let runtime = java(#"openjdk version "25.0.1""#)
        func name(_ environment: [String: String]) -> String {
            WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches, environment: environment)
                .lastPathComponent
        }
        let plain = name([:])
        XCTAssertNotEqual(plain, name(["JAVA_TOOL_OPTIONS": "-XX:+UseZGC"]))
        XCTAssertEqual(name(["JAVA_TOOL_OPTIONS": "-XX:+UseZGC"]), name(["Java_Tool_Options": "-XX:+UseZGC"]))
        XCTAssertEqual(plain, name(["PATH": "/usr/bin"]), "other variables change nothing")
    }

    func testDiscardTakesTheRecordingAndWhatWasMadeFromIt() throws {
        let plan = JavaWarmStart.plan(
            java: java(#"openjdk version "25.0.1""#),
            jar: jar,
            heapGB: 8,
            recording: true,
            in: caches
        )
        WarmStartFiles.prepare(for: plan)
        let recording = try XCTUnwrap(plan.recording)
        try FileTools.write(Data(), to: recording)
        try FileTools.write(Data(), to: WarmStartFiles.pending(for: recording))
        WarmStartFiles.discard(plan)
        XCTAssertFalse(FileTools.exists(recording))
        XCTAssertFalse(FileTools.exists(WarmStartFiles.pending(for: recording)))
    }

    func testReadingACacheCountsAsUsingIt() throws {
        let runtime = java(#"openjdk version "25.0.1""#)
        let cache = WarmStartFiles.cacheFile(java: runtime, jar: jar, heapGB: 8, in: caches)
        Folders.ensure(caches)
        try FileTools.write(Data("cache".utf8), to: cache)
        let old = Date().addingTimeInterval(-2 * WarmStartFiles.staleAfter)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: cache.path)
        WarmStartFiles.prepare(
            for: JavaWarmStart.plan(java: runtime, jar: jar, heapGB: 8, recording: false, in: caches)
        )
        let touched = try XCTUnwrap(FileTools.modified(of: cache))
        XCTAssertGreaterThan(touched, Date().addingTimeInterval(-60))
    }

    func testARecordingGetsItsFolderOnlyWhenPrepared() {
        let plan = JavaWarmStart.plan(
            java: java(#"openjdk version "25.0.1""#),
            jar: jar,
            heapGB: 8,
            recording: true,
            in: caches
        )
        XCTAssertFalse(FileTools.exists(caches), "planning writes nothing")
        WarmStartFiles.prepare(for: plan)
        XCTAssertTrue(FileTools.isDirectory(caches))
    }
}
