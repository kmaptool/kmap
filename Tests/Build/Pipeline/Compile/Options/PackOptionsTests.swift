import XCTest

@testable import kmap

final class PackOptionsTests: MapOptionsTestCase {
    func testAPackingRunIsTheModeThenTheIdentityThenTheInputs() throws {
        let tiles = ["63070001.img", "63070002.img"].map { scratch.appendingPathComponent($0) }
        let typ = scratch.appendingPathComponent("plain.typ")
        try FileTools.write(Data("typ".utf8), to: typ)
        let arguments = pack(context(), typ: typ)
            .arguments(
                mode: "--gmapi",
                areaName: "here",
                outputDir: scratch,
                options: ["--show-profiles=1"],
                inputs: tiles
            )
        XCTAssertEqual(arguments.firstIndex(of: "--gmapi"), arguments.firstIndex(of: "/tools/mkgmap.jar")! + 1)
        for option in ["--family-id=6307", "--output-dir=\(scratch.path)", "--show-profiles=1", "--index"] {
            XCTAssertTrue(arguments.contains(option), option)
        }
        XCTAssertTrue(arguments.contains { $0.hasPrefix("--product-version=") })
        XCTAssertEqual(arguments.suffix(3), tiles.map(\.path) + [typ.path])
    }

    func testATypThatIsNotOnDiskIsLeftOut() throws {
        let typ = scratch.appendingPathComponent("plain.typ"), tiles = [scratch.appendingPathComponent("1.img")]
        let pack = self.pack(context(), typ: typ)
        XCTAssertEqual(pack.inputs(addingTypTo: tiles), tiles)
        try FileTools.write(Data("typ".utf8), to: typ)
        XCTAssertEqual(pack.inputs(addingTypTo: tiles), tiles + [typ])
    }
}
