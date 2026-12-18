import XCTest

@testable import kmap

final class OwnJavaTests: XCTestCase {
    private func tree(
        _ folders: [String],
        executable: Set<String>
    ) -> (contents: (URL) -> [String], exists: (URL) -> Bool) {
        (
            { url in url.path.hasSuffix("/jdk") ? folders : [] },
            { url in executable.contains(url.path) }
        )
    }

    func testTheJdkUnpacksIntoAVersionNamedFolder() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(["jdk-21.0.1+12"], executable: ["/tools/jdk/jdk-21.0.1+12/bin/java"])
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .linux,
                contents: machine.contents,
                exists: machine.exists
            )?.path,
            "/tools/jdk/jdk-21.0.1+12/bin/java"
        )
    }

    func testOnAMacTheRuntimeSitsInsideTheBundle() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(
            ["jdk-21.0.1+12"],
            executable: ["/tools/jdk/jdk-21.0.1+12/Contents/Home/bin/java"]
        )
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .macOS,
                contents: machine.contents,
                exists: machine.exists
            )?.path,
            "/tools/jdk/jdk-21.0.1+12/Contents/Home/bin/java"
        )
    }

    func testOnWindowsItIsJavaExe() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(
            ["jdk-21.0.1+12"],
            executable: ["/tools/jdk/jdk-21.0.1+12/bin/java.exe"]
        )
        XCTAssertEqual(
            OwnJava.java(
                under: root,
                on: .windows,
                contents: machine.contents,
                exists: machine.exists
            )?
            .lastPathComponent,
            "java.exe"
        )
    }

    func testAnArchiveWithNoJavaInsideAnswersNothing() {
        let root = URL(fileURLWithPath: "/tools/jdk")
        let machine = tree(["docs"], executable: [])
        XCTAssertNil(
            OwnJava.java(
                under: root,
                on: .linux,
                contents: machine.contents,
                exists: machine.exists
            )
        )
    }
}
