import XCTest

@testable import kmap

final class JavaLocationsTests: XCTestCase {
    private func nothing(_ path: String) -> [String] { [] }
    private func noProgram(_ name: String, _ environment: [String: String]) -> String? { nil }

    func testWhatThePersonSetInSettingsIsTriedBeforeAnythingElse() {
        let candidates = JavaLocations.all(
            on: .linux,
            configured: "/opt/jdk21/bin/java",
            environment: ["JAVA_HOME": "/usr/lib/jvm/one"],
            which: noProgram,
            contents: nothing,
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.first, "/opt/jdk21/bin/java")
    }

    func testJavaHomeBeatsThePathBecauseItIsWhatTheVersionManagerSet() {
        let candidates = JavaLocations.all(
            on: .linux,
            environment: ["JAVA_HOME": "/home/k/.sdkman/candidates/java/current"],
            which: { _, _ in "/usr/bin/java" },
            contents: nothing,
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.first, "/home/k/.sdkman/candidates/java/current/bin/java")
        XCTAssertTrue(candidates.contains("/usr/bin/java"))
    }

    func testTheWellKnownPlacesAreStillThereBehindThePath() {
        let candidates = JavaLocations.all(
            on: .linux,
            environment: [:],
            which: noProgram,
            contents: nothing,
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.last, "/usr/bin/java")
        XCTAssertTrue(candidates.contains("/usr/lib/jvm/default-java/bin/java"))
    }

    func testTheMacShimIsAskedOnAMacAndNowhereElse() {
        var asked = 0
        let home = { () -> String? in
            asked += 1; return "/Library/Java/JavaVirtualMachines/21.jdk/Contents/Home"
        }
        let mac = JavaLocations.all(
            on: .macOS,
            environment: [:],
            which: noProgram,
            contents: nothing,
            macJavaHome: home
        )
        XCTAssertEqual(
            mac.first,
            "/Library/Java/JavaVirtualMachines/21.jdk/Contents/Home/bin/java"
        )
        XCTAssertEqual(asked, 1)
        _ = JavaLocations.all(
            on: .linux,
            environment: [:],
            which: noProgram,
            contents: nothing,
            macJavaHome: home
        )
        _ = JavaLocations.all(
            on: .windows,
            environment: [:],
            which: noProgram,
            contents: nothing,
            macJavaHome: home
        )
        XCTAssertEqual(asked, 1)
    }

    func testAWindowsJdkIsFoundByLookingInsideTheVendorsFolder() {
        // Each vendor has a folder per version.
        let candidates = JavaLocations.all(
            on: .windows,
            environment: ["ProgramFiles": #"C:\Program Files"#],
            which: noProgram,
            contents: { $0 == #"C:\Program Files\Microsoft"# ? ["jdk-21.0.5.11-hotspot"] : [] },
            macJavaHome: { nil }
        )
        XCTAssertEqual(
            candidates.first,
            #"C:\Program Files\Microsoft\jdk-21.0.5.11-hotspot\bin\java.exe"#
        )
    }

    func testTheNewestJdkIsTriedFirstEvenThoughItSortsEarlier() {
        // As text "jdk-9" comes after "jdk-21".
        let candidates = JavaLocations.all(
            on: .windows,
            environment: [:],
            which: noProgram,
            contents: { $0.hasSuffix(#"\Java"#) ? ["jdk-9", "jdk-21", "jdk-17", "jre-8"] : [] },
            macJavaHome: { nil }
        )
        let names = candidates.map { $0.split(separator: "\\").dropLast(2).last.map(String.init) ?? "" }
        XCTAssertEqual(names, ["jdk-21", "jdk-17", "jdk-9", "jre-8"])
    }

    func testAnythingThatIsNotAJdkFolderIsIgnored() {
        let candidates = JavaLocations.all(
            on: .windows,
            environment: [:],
            which: noProgram,
            contents: { $0.hasSuffix(#"\Microsoft"#) ? ["jdk-21", "Edge", "OneDrive", "VFS"] : [] },
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.count, 1)
        XCTAssertTrue(candidates[0].contains("jdk-21"))
    }

    func testJavaHomeOnWindowsIsSpelledTheWindowsWay() {
        let candidates = JavaLocations.all(
            on: .windows,
            environment: ["JAVA_HOME": #"C:\Program Files\Microsoft\jdk-21"#],
            which: noProgram,
            contents: nothing,
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.first, #"C:\Program Files\Microsoft\jdk-21\bin\java.exe"#)
    }

    func testATrailingBackslashOnJavaHomeDoesNotBecomeADoubleOne() {
        // `C:\jdk\\bin\java.exe` opens nothing.
        let candidates = JavaLocations.all(
            on: .windows,
            environment: ["JAVA_HOME": #"C:\jdk\"#],
            which: noProgram,
            contents: nothing,
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.first, #"C:\jdk\bin\java.exe"#)
    }

    func testAPerUserInstallIsLookedForToo() {
        // An installer without administrator rights.
        let candidates = JavaLocations.all(
            on: .windows,
            environment: ["LOCALAPPDATA": #"C:\Users\k\AppData\Local"#],
            which: noProgram,
            contents: {
                $0 == #"C:\Users\k\AppData\Local\Programs\Eclipse Adoptium"#
                    ? ["jdk-21.0.5.11-hotspot"] : []
            },
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.count, 1)
        XCTAssertTrue(candidates[0].hasPrefix(#"C:\Users\k\AppData\Local"#))
    }

    func testProgramFilesIsReadFromTheEnvironmentBecauseItIsNotAlwaysOnC() {
        let candidates = JavaLocations.all(
            on: .windows,
            environment: ["ProgramFiles": #"D:\Programs"#],
            which: noProgram,
            contents: { $0.hasPrefix(#"D:\Programs"#) ? ["jdk-21"] : [] },
            macJavaHome: { nil }
        )
        XCTAssertEqual(candidates.first, #"D:\Programs\Microsoft\jdk-21\bin\java.exe"#)
    }

    func testVersionsAreComparedByTheirNumbersAndNotAsText() {
        XCTAssertTrue(JavaLocations.newer("jdk-21", than: "jdk-9"))
        XCTAssertTrue(JavaLocations.newer("jdk-21.0.5", than: "jdk-21.0.4"))
        XCTAssertTrue(JavaLocations.newer("jdk-17.0.9", than: "jdk-17"))
        XCTAssertFalse(JavaLocations.newer("jre-8", than: "jdk-21"))
        XCTAssertFalse(JavaLocations.newer("jdk-21", than: "jdk-21"))
    }

    func testOnlyTheSettingAndJavaHomeNameAJava() {
        XCTAssertEqual(
            JavaLocations.named(
                on: .linux,
                configured: "/x/java",
                environment: ["JAVA_HOME": "/jdk", "PATH": "/usr/bin"]
            ),
            ["/x/java", "/jdk/bin/java"]
        )
        XCTAssertEqual(JavaLocations.named(on: .linux, configured: "", environment: ["PATH": "/usr/bin"]), [])
    }

    private func candidates(
        own: String?,
        path: String?,
        environment: [String: String] = [:]
    ) -> [String] {
        JavaLocations.all(
            on: .linux,
            configured: "",
            environment: environment,
            which: { name, _ in name == "java" ? path : nil },
            contents: { _ in [] },
            ownJava: { _ in own },
            macJavaHome: { nil }
        )
    }

    func testAJavaTheUserInstalledDeliberatelyWinsOverTheOneKmapFetched() {
        let found = candidates(
            own: "/home/u/.kmap/tools/jdk/jdk-21/bin/java",
            path: "/usr/bin/java"
        )
        let onPath = try? XCTUnwrap(found.firstIndex(of: "/usr/bin/java"))
        let own = try? XCTUnwrap(found.firstIndex(of: "/home/u/.kmap/tools/jdk/jdk-21/bin/java"))
        XCTAssertNotNil(onPath)
        XCTAssertNotNil(own)
        XCTAssertLessThan(onPath ?? 0, own ?? 0)
    }

    func testTheOneKmapFetchedBeatsTheWellKnownGuesses() {
        let found = candidates(own: "/home/u/.kmap/tools/jdk/jdk-21/bin/java", path: nil)
        let own = found.firstIndex(of: "/home/u/.kmap/tools/jdk/jdk-21/bin/java")
        let guess = found.firstIndex(of: "/usr/bin/java")
        XCTAssertNotNil(own)
        XCTAssertNotNil(guess)
        XCTAssertLessThan(own ?? 0, guess ?? 0)
    }

    func testWithNoJdkOfItsOwnTheListIsWhatItAlwaysWas() {
        XCTAssertFalse(candidates(own: nil, path: nil).contains { $0.contains(".kmap") })
    }
}
