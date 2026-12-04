import XCTest

@testable import kmap

final class StyleCatalogTests: XCTestCase {
    /// As saved by 1.7.3.
    func testAFolderIDOfARecoveredStyleFindsItsLibraryStyle() {
        let typ = URL(fileURLWithPath: "/typ/My Map.txt")
        let recovered = MapStyle(
            id: "typ:my-map",
            name: "My Map",
            summary: "",
            origin: .importedTYP(typ),
            styleDirectory: URL(fileURLWithPath: "/styles/recovered-my-map", isDirectory: true),
            typURL: typ,
            familyID: 6324,
            productID: 1
        )
        XCTAssertEqual(StyleCatalog.find("dir:recovered-my-map", in: [recovered])?.id, "typ:my-map")
        XCTAssertEqual(StyleCatalog.find("typ:my-map", in: [recovered])?.id, "typ:my-map")
        XCTAssertNil(StyleCatalog.find("dir:recovered-other", in: [recovered]))
    }

    func testTheBuiltinStylesComeFirstWithTheirTypWritten() throws {
        let styles = StyleCatalog().availableStyles()
        XCTAssertEqual(styles.prefix(5).map(\.id), ["plain"] + ShippedPalette.all.map(\.id))
        XCTAssertNil(styles[0].typURL)
        for (style, palette) in zip(styles.dropFirst(), ShippedPalette.all) {
            let typ = try XCTUnwrap(style.typURL)
            XCTAssertEqual(try String(contentsOf: typ, encoding: .utf8), try palette.typText())
            XCTAssertEqual(style.familyID, palette.familyID)
        }
    }

    func testAFolderWithRulesIsAStyleUnlessItIsKmaps() throws {
        let name = "catalog-\(UUID().uuidString.prefix(8))".lowercased()
        let mine = Paths.styles.appendingPathComponent(name),
            empty = Paths.styles.appendingPathComponent(name + "-empty")
        let ours = StyleFolders.staging(for: name)
        defer { for folder in [mine, empty, ours] { FileTools.removeIfPresent(folder) } }
        for folder in [mine, empty, ours] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for folder in [mine, ours] { try FileTools.write("a=b [0x01]", to: folder.appendingPathComponent("lines")) }
        let found = StyleCatalog().availableStyles().filter { $0.id.contains(name) }
        XCTAssertEqual(found.map(\.id), ["dir:" + name])
        XCTAssertEqual(found.first?.styleDirectory?.lastPathComponent, name)
        XCTAssertNotNil(StyleCatalog().style(id: "dir:" + name))
    }

    func testTheTypOfAFolderIsTheFileThatIsOne() throws {
        let name = "catalog-\(UUID().uuidString.prefix(8))".lowercased(),
            folder = Paths.styles.appendingPathComponent(name)
        defer { FileTools.removeIfPresent(folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (file, text) in [
            ("lines", "a=b [0x01]"), ("a-readme.txt", "how I made it"),
            ("look.txt", "[_id]\nFID=4321\nProductCode=1\n[end]\n")
        ] { try FileTools.write(text, to: folder.appendingPathComponent(file)) }
        let style = try XCTUnwrap(StyleCatalog().style(id: "dir:" + name))
        XCTAssertEqual(style.typURL?.lastPathComponent, "look.txt")
        XCTAssertEqual(style.familyID, 4321)
        XCTAssertEqual(StyleIDOwners.load()["dir:" + name], name, "the id stays with it")
    }
}
