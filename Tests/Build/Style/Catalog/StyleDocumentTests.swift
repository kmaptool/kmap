import XCTest

@testable import kmap

final class StyleDocumentTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("doc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func load(typ name: String?, _ bytes: Data = Data(TypFixture.source.utf8)) throws -> StyleDocument {
        let typ = name.map(folder.appendingPathComponent)
        if let typ { try FileTools.write(bytes, to: typ) }
        return StyleDocument.load(
            MapStyle(
                id: "x",
                name: "x",
                summary: "",
                origin: .customDirectory(folder),
                styleDirectory: folder,
                typURL: typ,
                familyID: 1,
                productID: 1
            )
        )
    }

    func testATextTypIsReadWhateverTheCaseOfItsName() throws {
        for name in ["a.txt", "b.TXT"] {
            let document = try load(typ: name)
            XCTAssertEqual(document.availability, .source, name)
            XCTAssertTrue(document.isReadable, name)
            XCTAssertEqual(document.sourceURL?.lastPathComponent, name)
        }
    }

    func testACompiledTypIsNamedButNotRead() throws {
        let document = try load(typ: "a.typ")
        XCTAssertEqual(document.availability, .binary)
        XCTAssertNil(document.source)
        XCTAssertEqual(document.sourceURL?.lastPathComponent, "a.typ")
    }

    func testAStyleWithoutATypOrWithATextThatIsGoneHasNone() throws {
        XCTAssertEqual(try load(typ: nil).availability, .none)
        XCTAssertNil(try load(typ: nil).sourceURL)
        let style = try load(typ: "gone.txt").style
        try FileManager.default.removeItem(at: folder.appendingPathComponent("gone.txt"))
        let document = StyleDocument.load(style)
        XCTAssertEqual(document.availability, .none)
        XCTAssertEqual(document.sourceURL?.lastPathComponent, "gone.txt")
    }

    func testTheRulesAreThoseOfTheStyle() throws {
        XCTAssertNil(try load(typ: nil).rules)
        try FileTools.write("shop=car [0x2f07 resolution 24]\n", to: folder.appendingPathComponent("points"))
        XCTAssertEqual(try load(typ: nil).rules?.codes(.point), [0x2f07])
    }
}
