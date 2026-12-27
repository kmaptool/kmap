import XCTest

@testable import kmap

final class ArchiveTests: XCTestCase {
    private let unzip = Archive(tool: .unzip, path: "/usr/bin/unzip")
    private let bsdtar = Archive(tool: .tar, path: #"C:\Windows\System32\tar.exe"#)
    private let jar = URL(fileURLWithPath: "/home/k/.kmap/tools/mkgmap/mkgmap.jar")

    func testTheUnixesUseUnzipAndAreToldWhereItActuallyIs() {
        // /usr/bin/unzip is absent from a slim base image.
        let found = Archive.found(on: .linux, which: { $0 == "unzip" ? "/opt/bin/unzip" : nil })
        XCTAssertEqual(found, Archive(tool: .unzip, path: "/opt/bin/unzip"))
    }

    func testWindowsUsesTheTarItShipsWithBecauseItHasNeverHadUnzip() {
        let found = Archive.found(on: .windows, which: { $0 == "tar" ? #"C:\Windows\System32\tar.exe"# : nil })
        XCTAssertEqual(found?.tool, .tar)
    }

    func testLinuxIsNeverGivenGnuTarBecauseItCannotReadAZipAtAll() {
        // GNU tar reads no zip.
        XCTAssertNil(Archive.found(on: .linux, which: { $0 == "tar" ? "/usr/bin/tar" : nil }))
        XCTAssertNil(Archive.found(on: .macOS, which: { $0 == "tar" ? "/usr/bin/tar" : nil }))
        XCTAssertNil(Archive.found(on: .wsl, which: { $0 == "tar" ? "/usr/bin/tar" : nil }))
    }

    func testAMachineWithNeitherSaysSo() {
        XCTAssertNil(Archive.found(on: .windows, which: { _ in nil }))
    }

    func testListingNamesEveryEntryWithoutUnpackingAnything() {
        XCTAssertEqual(unzip.listing(of: jar).arguments, ["-l", jar.nativePath])
        XCTAssertEqual(bsdtar.listing(of: jar).arguments, ["-tf", jar.nativePath])
    }

    func testReadingOneEntrySendsItToStandardOutputRatherThanToDisk() {
        XCTAssertEqual(
            unzip.read("mkgmap-version.properties", from: jar).arguments,
            ["-P", "", "-p", jar.nativePath, "mkgmap-version.properties"]
        )
        // Without the O bsdtar writes a file.
        XCTAssertEqual(
            bsdtar.read("mkgmap-version.properties", from: jar).arguments,
            ["-xOf", jar.nativePath, "mkgmap-version.properties"]
        )
    }

    func testTheProgramItselfIsTheOneThatWasFound() {
        XCTAssertEqual(unzip.read("x", from: jar).executable, "/usr/bin/unzip")
        XCTAssertEqual(bsdtar.listing(of: jar).executable, #"C:\Windows\System32\tar.exe"#)
    }

    func testUnpackingCannotStopAndAskWhetherToOverwrite() {
        // A child has no terminal to answer on.
        let into = URL(fileURLWithPath: "/tmp/staging", isDirectory: true)
        XCTAssertTrue(unzip.unpack(jar, into: into).arguments.contains("-o"))
        XCTAssertEqual(
            bsdtar.unpack(jar, into: into).arguments,
            ["-xf", jar.nativePath, "-C", into.nativePath]
        )
    }

    func testThePatternsGoWhereEachToolExpectsThem() {
        let into = URL(fileURLWithPath: "/tmp/staging", isDirectory: true)
        XCTAssertEqual(
            unzip.unpack(jar, into: into, matching: ["styles/default/*"]).arguments,
            ["-P", "", "-q", "-o", jar.nativePath, "styles/default/*", "-d", into.nativePath]
        )
        XCTAssertEqual(
            bsdtar.unpack(jar, into: into, matching: ["styles/default/*"]).arguments,
            ["-xf", jar.nativePath, "-C", into.nativePath, "styles/default/*"]
        )
    }

    func testAnEntryIsNoGlob() {
        XCTAssertEqual(Archive.pattern(of: "[L36]/N44E034.hgt"), #"\[L36\]/N44E034.hgt"#)
        XCTAssertEqual(Archive.pattern(of: #"a*b?c\d"#), #"a\*b\?c\\d"#)
    }

    func testOnlyUnzipHasAWarningAndAFullDisk() {
        XCTAssertEqual([0, 1, 50].map(unzip.hasUnpacked), [true, true, false])
        XCTAssertEqual([0, 1, 50].map(bsdtar.hasUnpacked), [true, false, false])
        XCTAssertEqual([0, 1, 50].map(unzip.isDiskFull), [false, false, true])
        XCTAssertFalse(bsdtar.isDiskFull(50))
    }

    func testWithNoPatternTheWholeArchiveComesOut() {
        let into = URL(fileURLWithPath: "/tmp/staging", isDirectory: true)
        for archive in [unzip, bsdtar] {
            let arguments = archive.unpack(jar, into: into).arguments
            XCTAssertFalse(arguments.contains { $0.contains("*") }, "\(archive.path)")
        }
    }

    func testWindowsIsNotSentToInstallSomethingThatIsPartOfWindows() {
        let note = Archive.missingNote(on: .windows)
        XCTAssertFalse(note.contains("winget"), note)
        XCTAssertTrue(note.contains("1803"), note)
        XCTAssertTrue(Archive.missingNote(on: .linux).contains("unzip"))
        XCTAssertFalse(Archive.missingNote(.tarGzip, on: .linux).contains("unzip"))
    }

    /// kmap can install unzip while it runs.
    func testTheAnswerIsAskedAgainAfterForgetting() {
        defer { Archive.forget() }
        let installed = Archive(tool: .unzip, path: "/opt/unzip")
        Archive.forget()
        XCTAssertNil(Archive.remembered { nil })
        XCTAssertNil(Archive.remembered { installed }, "asked once until told to forget")
        Archive.forget()
        XCTAssertEqual(Archive.remembered { installed }, installed)
    }
}
