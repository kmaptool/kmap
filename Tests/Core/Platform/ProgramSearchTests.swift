import XCTest

@testable import kmap

/// The environment and the files are parameters, so the rules of a platform are tested on any
/// other.
final class ProgramSearchTests: XCTestCase {
    // MARK: The search path

    func testSomethingOnThePathIsFoundWhereThePathSaysItIs() {
        let found = ProgramSearch.which(
            "java",
            environment: ["PATH": "/opt/bin:/usr/bin"],
            on: .linux,
            exists: { $0 == "/usr/bin/java" }
        )
        XCTAssertEqual(found, "/usr/bin/java")
    }

    func testTheEarlierDirectoryOnThePathWins() {
        let found = ProgramSearch.which(
            "java",
            environment: ["PATH": "/opt/bin:/usr/bin"],
            on: .linux,
            exists: { _ in true }
        )
        XCTAssertEqual(found, "/opt/bin/java")
    }

    func testAPathThatIsAlreadyAPathIsNotSearchedFor() {
        XCTAssertEqual(
            ProgramSearch.which(
                "/usr/local/bin/java",
                environment: [:],
                on: .linux,
                exists: { _ in true }
            ),
            "/usr/local/bin/java"
        )
        XCTAssertNil(
            ProgramSearch.which(
                "/usr/local/bin/java",
                environment: [:],
                on: .linux,
                exists: { _ in false }
            )
        )
    }

    func testAnEmptyPathStillHasSomewhereToLook() {
        // A launcher or a service may start a program without PATH.
        XCTAssertEqual(
            ProgramSearch.which(
                "unzip",
                environment: [:],
                on: .linux,
                exists: { $0 == "/usr/bin/unzip" }
            ),
            "/usr/bin/unzip"
        )
    }

    func testNothingIsFoundWhenNothingIsThere() {
        XCTAssertNil(
            ProgramSearch.which(
                "kdialog",
                environment: ["PATH": "/usr/bin"],
                on: .linux,
                exists: { _ in false }
            )
        )
    }

    // MARK: Windows spells the path differently

    func testWindowsSplitsThePathOnSemicolonsBecauseEveryEntryStartsWithADriveLetter() {
        let path = #"C:\Program Files\Java\bin;C:\Windows\System32"#
        XCTAssertEqual(
            Array(ProgramSearch.directories(["PATH": path], on: .windows).prefix(2)),
            [#"C:\Program Files\Java\bin"#, #"C:\Windows\System32"#]
        )
        // By colons a drive letter would be apart from its path: "C", "\Program Files...".
        XCTAssertEqual(ProgramSearch.directories(["PATH": path], on: .linux).first, "C")
    }

    func testWindowsWithNoPathAtAllStillKnowsWhereWindowsKeepsItsPrograms() {
        let fallbacks = ProgramSearch.directories(["SystemRoot": #"D:\Windows"#], on: .windows)
        XCTAssertEqual(fallbacks, [#"D:\Windows\System32"#, #"D:\Windows"#])
        // The usual place.
        XCTAssertTrue(ProgramSearch.directories([:], on: .windows).contains(#"C:\Windows\System32"#))
    }

    func testWhatIsAlreadyOnThePathIsNotAddedToItAgain() {
        let path = #"C:\Windows\System32"#
        XCTAssertEqual(
            ProgramSearch.directories(
                ["PATH": path, "SystemRoot": #"C:\Windows"#],
                on: .windows
            ),
            [#"C:\Windows\System32"#, #"C:\Windows"#]
        )
    }

    // MARK: What makes a file a program

    func testUnixDecidesByTheExecuteBitAndSoHasNoSuffixesToTry() {
        XCTAssertEqual(ProgramSearch.suffixes([:], on: .linux), [""])
        XCTAssertEqual(
            ProgramSearch.suffixes(["PATHEXT": ".EXE"], on: .macOS),
            [""],
            "PATHEXT means nothing here even when something has set it"
        )
    }

    func testWindowsDecidesByExtensionAndPathextIsTheList() {
        let suffixes = ProgramSearch.suffixes(["PATHEXT": ".COM;.EXE;.BAT"], on: .windows)
        XCTAssertEqual(suffixes, ["", ".com", ".exe", ".bat"])
    }

    func testWindowsWithNoPathextFallsBackToTheOnesEveryWindowsHas() {
        XCTAssertEqual(
            ProgramSearch.suffixes([:], on: .windows),
            ["", ".com", ".exe", ".bat", ".cmd"]
        )
    }

    func testJavaIsFoundAsJavaExeBecauseNobodyTypesTheExtension() {
        // Requested as "java".
        let found = ProgramSearch.which(
            "java",
            environment: ["PATH": #"C:\Program Files\Java\bin"#],
            on: .windows,
            exists: { $0 == #"C:\Program Files\Java\bin\java.exe"# }
        )
        XCTAssertEqual(found, #"C:\Program Files\Java\bin\java.exe"#)
    }

    func testANameGivenWithItsExtensionIsFoundAsWrittenAndNotAsExeExe() {
        // The extension is not added twice.
        let found = ProgramSearch.which(
            "powershell.exe",
            environment: ["PATH": #"C:\Windows"#],
            on: .windows,
            exists: { $0 == #"C:\Windows\powershell.exe"# }
        )
        XCTAssertEqual(found, #"C:\Windows\powershell.exe"#)
    }

    func testTheDirectoryVariesSlowerThanTheExtension() {
        // The first folder goes first, whatever the extension.
        let found = ProgramSearch.which(
            "mkgmap",
            environment: ["PATH": #"C:\Tools;C:\Other"#],
            on: .windows,
            exists: {
                $0 == #"C:\Tools\mkgmap.bat"#
                    || $0 == #"C:\Other\mkgmap"#
            }
        )
        XCTAssertEqual(found, #"C:\Tools\mkgmap.bat"#)
    }

    func testABackslashPathIsUsedAsGivenRatherThanJoinedOntoEveryPathEntry() {
        let full = #"C:\Program Files\Java\bin\java.exe"#
        XCTAssertEqual(
            ProgramSearch.which(
                full,
                environment: ["PATH": #"C:\Windows"#],
                on: .windows,
                exists: { $0 == full }
            ),
            full
        )
        // The extension is added here too.
        XCTAssertEqual(
            ProgramSearch.which(
                #"C:\Tools\splitter"#,
                environment: [:],
                on: .windows,
                exists: { $0 == #"C:\Tools\splitter.bat"# }
            ),
            #"C:\Tools\splitter.bat"#
        )
    }

    func testABackslashIsJustACharacterOnLinuxAndNotAPathSeparator() {
        // On Linux a file may have such a name.
        XCTAssertEqual(
            ProgramSearch.which(
                #"odd\name"#,
                environment: ["PATH": "/usr/bin"],
                on: .linux,
                exists: { $0 == #"/usr/bin/odd\name"# }
            ),
            #"/usr/bin/odd\name"#
        )
    }

    func testADirectoryThatAlreadyEndsInASeparatorDoesNotGetASecondOne() {
        XCTAssertEqual(
            ProgramSearch.which(
                "java",
                environment: ["PATH": #"C:\Tools\"#],
                on: .windows,
                exists: { $0 == #"C:\Tools\java.exe"# }
            ),
            #"C:\Tools\java.exe"#
        )
    }
}
