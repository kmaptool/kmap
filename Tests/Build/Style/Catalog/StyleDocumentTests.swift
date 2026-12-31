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

    func testAFileThatIsGoneIsToldFromAStyleWithoutOne() throws {
        XCTAssertEqual(try load(typ: nil).availability, .none)
        XCTAssertNil(try load(typ: nil).sourceURL)
        let style = try load(typ: "gone.txt").style
        try FileManager.default.removeItem(at: folder.appendingPathComponent("gone.txt"))
        let document = StyleDocument.load(style)
        XCTAssertEqual(document.availability, .missing)
        XCTAssertEqual(document.sourceURL?.lastPathComponent, "gone.txt")
    }

    /// As the TYP of a built-in style, which a build writes again.
    func testAFileOutsideTheLibraryIsReadOnly() throws {
        let document = try load(typ: "a.txt")
        XCTAssertNil(document.style.libraryFile)
        XCTAssertFalse(document.isEditable)
        XCTAssertThrowsError(try document.editableURL()) {
            guard case TypLibraryError.readOnly = $0 else { return XCTFail("\($0)") }
        }

        let file = try TypLibrary.adopt(source: TypFixture.source, named: "zz-\(UUID().uuidString.prefix(8))")
        defer { FileTools.removeIfPresent(file) }
        let style = try XCTUnwrap(StyleCatalog.libraryStyle(at: file))
        XCTAssertEqual(style.libraryFile?.lastPathComponent, file.lastPathComponent)
        XCTAssertEqual(try StyleDocument.load(style).editableURL().lastPathComponent, file.lastPathComponent)
    }

    func testTheRulesAreThoseOfTheStyle() throws {
        XCTAssertNil(try load(typ: nil).rules)
        try FileTools.write("shop=car [0x2f07 resolution 24]\n", to: folder.appendingPathComponent("points"))
        XCTAssertEqual(try load(typ: nil).rules?.codes(.point), [0x2f07])
    }

    func testAFileThatDoesNotReadIsToldFromAMissingOne() throws {
        Folders.ensure(folder.appendingPathComponent("a.txt"))
        for (name, availability) in [("a.txt", TypAvailability.unreadable), ("b.txt", .missing)] {
            let style = MapStyle(
                id: "x",
                name: "x",
                summary: "",
                origin: .customDirectory(folder),
                styleDirectory: nil,
                typURL: folder.appendingPathComponent(name),
                familyID: 1,
                productID: 1
            )
            XCTAssertEqual(StyleDocument.load(style).availability, availability)
        }
    }
}
