import XCTest

@testable import kmap

final class MakeGPICommandTests: XCTestCase {
    func testEveryFlagReachesThePass() throws {
        let source = URL(fileURLWithPath: "/a.pbf"), out = URL(fileURLWithPath: "/b.gpi")
        let plain = try MakeGPICommand.pass(CLIFlags([]), from: source, to: out)
        XCTAssertEqual(plain.sources, [source])
        XCTAssertEqual(plain.destination, out)
        XCTAssertFalse(plain.showsOnMap)
        let flags = [
            "--codepage=cp1252", "--category=Mine", "--prefer=en", "--show-on-map", "--exclude=amenity=cafe",
            "--exclude=shop=*"
        ]
        let asked = try MakeGPICommand.pass(CLIFlags(flags), from: source, to: out)
        XCTAssertEqual(asked.codePage, 1252)
        XCTAssertEqual(asked.category, "Mine")
        XCTAssertEqual(asked.language, "en")
        XCTAssertEqual(asked.nameOrder, ["name:en", "name"])
        XCTAssertTrue(asked.showsOnMap)
        XCTAssertTrue(asked.hidden.hides("amenity", "cafe") && asked.hidden.hides("shop", "bakery"))
        XCTAssertThrowsError(try MakeGPICommand.pass(CLIFlags(["--codepage=cp866"]), from: source, to: out))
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
