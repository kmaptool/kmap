import XCTest

@testable import kmap

final class EnvironmentLookupTests: XCTestCase {
    func testWindowsSpellsItPathAndMeansTheSameVariable() {
        // The name is `Path` on Windows.
        let environment = ["Path": #"C:\Windows"#, "ProgramW6432": "x"]
        XCTAssertEqual(environment.variable("PATH", on: .windows), #"C:\Windows"#)
        XCTAssertEqual(environment.variable("path", on: .windows), #"C:\Windows"#)
    }

    func testTheUnixesAreExactBecauseThereTheCaseIsRealMeaning() {
        // On Linux `Path` and `PATH` are 2 variables.
        let environment = ["Path": "/opt/bin"]
        XCTAssertNil(environment.variable("PATH", on: .linux))
        XCTAssertNil(environment.variable("PATH", on: .macOS))
        XCTAssertNil(environment.variable("PATH", on: .wsl))
        XCTAssertEqual(environment.variable("Path", on: .linux), "/opt/bin")
    }

    func testAnExactMatchIsTakenWithoutLookingFurther() {
        let environment = ["PATH": "right", "Path": "wrong"]
        XCTAssertEqual(environment.variable("PATH", on: .windows), "right")
    }

    func testSomethingThatIsNotThereIsNotThereEitherWay() {
        XCTAssertNil([String: String]().variable("PATH", on: .windows))
        XCTAssertNil(["HOME": "/home/k"].variable("PATH", on: .windows))
    }

    func testTheProgramSearchReadsAPathSpelledTheWindowsWay() {
        let found = ProgramSearch.which(
            "java",
            environment: ["Path": #"C:\jdk\bin"#],
            on: .windows,
            exists: { $0 == #"C:\jdk\bin\java.exe"# }
        )
        XCTAssertEqual(found, #"C:\jdk\bin\java.exe"#)
    }

    func testTheOtherWindowsVariablesAreReadTheSameWay() {
        // On Windows no variable depends on case.
        XCTAssertTrue(
            ProgramSearch.directories(["systemroot": #"D:\Windows"#], on: .windows)
                .contains(#"D:\Windows\System32"#)
        )
        XCTAssertEqual(
            ProgramSearch.suffixes(["pathext": ".EXE"], on: .windows),
            ["", ".exe"]
        )
        XCTAssertTrue(
            Paths.defaultRoot(.windows, environment: ["localappdata": #"D:\AppData"#])
                .nativePath.contains("AppData")
        )
    }
}
