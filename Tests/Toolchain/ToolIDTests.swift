import XCTest

@testable import kmap

final class ToolIDTests: XCTestCase {
    /// Of the command line, the settings file and `doctor --json`.
    func testTheNames() {
        XCTAssertEqual(
            ToolID.allCases.map(\.rawValue),
            ["mkgmap", "mkgmap-patch", "sea", "bounds", "java", "unzip"]
        )
        XCTAssertNil(ToolID(rawValue: "mkgmpa"))
    }

    func testAnInstallNamesWhatItNeedsFirst() {
        XCTAssertEqual(ToolID.patch.prerequisites, [.java, .mkgmap])
        XCTAssertEqual(ToolID.mkgmap.prerequisites, [.unzip])
        XCTAssertEqual(ToolID.sea.prerequisites, [])
    }

    func testOverlapReadsBothWays() {
        XCTAssertTrue(ToolID.patch.overlaps(.mkgmap))
        XCTAssertTrue(ToolID.mkgmap.overlaps(.patch))
        XCTAssertFalse(ToolID.sea.overlaps(.bounds), "2 packs fetch different things")
        XCTAssertFalse(ToolID.sea.overlaps(.sea), "a tool is not its own prerequisite")
    }

    func testOnlyJavaAndUnzipArePackages() {
        XCTAssertEqual(ToolID.allCases.filter { $0.package != nil }, [.java, .unzip])
        XCTAssertEqual(ToolID.java.package, .java)
        XCTAssertEqual(ToolID.unzip.package, .unzip)
    }
}
