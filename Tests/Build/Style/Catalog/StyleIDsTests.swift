import XCTest

@testable import kmap

final class StyleIDsTests: XCTestCase {
    func testTwoStylesOfOneIdAreToldApart() {
        func style(_ name: String) -> MapStyle {
            MapStyle(
                id: "dir:my-style",
                name: name,
                summary: "",
                origin: .builtin,
                styleDirectory: nil,
                typURL: nil,
                familyID: 6324,
                productID: 1
            )
        }
        XCTAssertEqual(
            StyleIDs.distinct([style("My Style"), style("my-style")]).map(\.id),
            ["dir:my-style", "dir:my-style-2"]
        )
        let own = MapStyle(
            id: "dir:my-style-2",
            name: "my-style-2",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
        XCTAssertEqual(
            StyleIDs.distinct([style("My Style"), style("my-style"), own]).map(\.id),
            ["dir:my-style", "dir:my-style-3", "dir:my-style-2"]
        )
    }

    func testAPlainIDStaysWithTheStyleThatHeldIt() {
        func style(_ file: String) -> MapStyle {
            MapStyle(
                id: "typ:topo",
                name: String(file.split(separator: ".")[0]),
                summary: "",
                origin: .importedTYP(URL(fileURLWithPath: "/typ/\(file)")),
                styleDirectory: nil,
                typURL: URL(fileURLWithPath: "/typ/\(file)"),
                familyID: 6324,
                productID: 1
            )
        }
        XCTAssertEqual(
            StyleIDs.distinct([style("Topo.typ"), style("topo.txt")], owners: ["typ:topo": "topo.txt"])
                .map(\.id),
            ["typ:topo-2", "typ:topo"]
        )
        XCTAssertEqual(
            StyleIDs.distinct([style("Topo.typ"), style("topo.txt")], owners: ["typ:topo": "gone.txt"])
                .map(\.id),
            ["typ:topo", "typ:topo-2"],
            "an owner no longer there holds nothing"
        )
    }

    func testANumberedRecoveredStyleHasAFolderOfItsOwn() {
        let folder = URL(fileURLWithPath: "/styles/recovered-my-map", isDirectory: true)
        func style(_ name: String, origin: StyleOrigin) -> MapStyle {
            MapStyle(
                id: "typ:my-map",
                name: name,
                summary: "",
                origin: origin,
                styleDirectory: folder,
                typURL: nil,
                familyID: 6324,
                productID: 1
            )
        }
        let typ = URL(fileURLWithPath: "/typ/My Map.typ")
        let both = StyleIDs.distinct([
            style("My Map", origin: .importedTYP(typ)), style("my-map", origin: .importedTYP(typ))
        ])
        XCTAssertEqual(both.map(\.styleDirectory?.lastPathComponent), ["recovered-my-map", "recovered-my-map-2"])
        let theirs = StyleIDs.distinct([
            style("My Map", origin: .customDirectory(folder)), style("my-map", origin: .customDirectory(folder))
        ])
        XCTAssertEqual(theirs.map(\.styleDirectory?.lastPathComponent), ["recovered-my-map", "recovered-my-map"])
    }

    func testANumberStaysWithItsStyle() {
        func style(_ file: String, id: String = "typ:topo") -> MapStyle {
            MapStyle(
                id: id,
                name: file,
                summary: "",
                origin: .importedTYP(URL(fileURLWithPath: "/typ/\(file)")),
                styleDirectory: nil,
                typURL: nil,
                familyID: 6324,
                productID: 1
            )
        }
        let owners = ["typ:topo": "a.typ", "typ:topo-3": "c.typ"]
        let styles = [style("b.typ"), style("c.typ"), style("a.typ")]
        XCTAssertEqual(StyleIDs.distinct(styles, owners: owners).map(\.id), ["typ:topo-2", "typ:topo-3", "typ:topo"])
        XCTAssertEqual(
            StyleIDs.distinct(styles + [style("topo-3.typ", id: "typ:topo-3")], owners: owners).map(\.id),
            ["typ:topo-2", "typ:topo-4", "typ:topo", "typ:topo-3"]
        )
    }

    /// A style that goes by a number can get its name back.
    func testANumberIsNeverTheNameOfAnotherStyle() {
        func style(_ file: String, id: String) -> MapStyle {
            MapStyle(
                id: id,
                name: file,
                summary: "",
                origin: .importedTYP(URL(fileURLWithPath: "/typ/\(file)")),
                styleDirectory: nil,
                typURL: nil,
                familyID: 6324,
                productID: 1
            )
        }
        let styles = [
            style("topo-2.txt", id: "typ:topo-2"), style("topo.txt", id: "typ:topo"), style("topo!.txt", id: "typ:topo")
        ]
        XCTAssertEqual(
            StyleIDs.distinct(styles, owners: ["typ:topo-2-2": "topo-2.txt"]).map(\.id),
            ["typ:topo-2-2", "typ:topo", "typ:topo-3"]
        )
    }
}
