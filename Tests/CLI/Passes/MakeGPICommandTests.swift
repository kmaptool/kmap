import XCTest

@testable import kmap

final class MakeGPICommandTests: XCTestCase {
    func testEveryFlagReachesThePass() {
        let source = URL(fileURLWithPath: "/a.pbf"), out = URL(fileURLWithPath: "/b.gpi")
        let plain = MakeGPICommand.pass(CLIFlags([]), from: source, to: out)
        XCTAssertEqual(plain.sources, [source])
        XCTAssertEqual(plain.destination, out)
        XCTAssertFalse(plain.showOnMap)
        let flags = [
            "--codepage=cp1252", "--category=Mine", "--prefer=ru", "--show-on-map", "--exclude=amenity=cafe",
            "--exclude=shop=*"
        ]
        let asked = MakeGPICommand.pass(CLIFlags(flags), from: source, to: out)
        XCTAssertEqual(asked.codepage, "cp1252")
        XCTAssertEqual(asked.category, "Mine")
        XCTAssertEqual(asked.prefer, "ru")
        XCTAssertTrue(asked.showOnMap)
        XCTAssertEqual(asked.exclude, ["amenity=cafe", "shop=*"])
    }

    /// It would have no effect.
    func testAWordThatIsNoTagIsNotExcluded() {
        for (flag, word) in [("cafe", "cafe"), ("amenity=cafe,shop", "shop"), ("amenity=", "amenity="), ("=x", "=x")] {
            var code: Int32 = 0
            let written = CLICapture.of {
                code = MakeGPICommand(arguments: ["a.pbf", "b.gpi", "--exclude=" + flag]).run()
            }
            XCTAssertEqual(code, CLIExit.refused, flag)
            XCTAssertEqual(written.error, "--exclude: \(word) is not key=value or key=*\n")
        }
    }
}
