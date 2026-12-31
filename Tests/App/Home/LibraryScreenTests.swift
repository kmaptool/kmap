import XCTest

@testable import kmap

/// The library lists the results of a build: card files and the BaseCamp folders beside them.
@MainActor
final class LibraryScreenTests: XCTestCase {
    private var ctx: AppContext!
    private var root: URL!

    override func setUp() {
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
            root = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("kmap-library-\(UUID().uuidString)", isDirectory: true)
            let settings = ctx.settings
            let output = settings.settings.outputDirectory
            settings.update { $0.outputDirectory = root.path }
            addTeardownBlock { @MainActor [root] in
                settings.update { $0.outputDirectory = output }
                if let root { try? FileManager.default.removeItem(at: root) }
            }
        }
    }

    private func drawn(_ screen: Screen) -> String {
        let surface = Surface()
        surface.resize(120, 30)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: surface, rect: Rect(x: 0, y: 0, w: 120, h: 30), ctx: ctx)
        return surface.asText()
    }

    func testABaseCampFolderIsListedBesideTheCardFile() async throws {
        let build = root.appendingPathComponent("2026-09-28_monaco", isDirectory: true)
        try FileManager.default.createDirectory(
            at: build.appendingPathComponent("kmap-2026.09-6300.gmap/Product1", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileTools.write(Data("img".utf8), to: build.appendingPathComponent("kmap-2026.09-6300.img"))
        try FileTools.write(Data("notes".utf8), to: build.appendingPathComponent("build-info.txt"))

        let text = drawn(LibraryScreen())
        XCTAssertTrue(text.contains("2026-09-28_monaco/kmap-2026.09-6300.img"), text)
        XCTAssertTrue(text.contains("2026-09-28_monaco/kmap-2026.09-6300.gmap"), text)
        XCTAssertFalse(text.contains("build-info.txt"), "the manifest is not a map")
        XCTAssertFalse(text.contains("Product1"), "a folder is one map, not its parts")
    }

    /// The size of a BaseCamp map is that of its files.
    func testABaseCampFolderWeighsWhatItHolds() async throws {
        let bundle = root.appendingPathComponent("2026-09-28_monaco/kmap-2026.09-6300.gmap", isDirectory: true)
        let product = bundle.appendingPathComponent("Product1", isDirectory: true)
        try FileManager.default.createDirectory(at: product, withIntermediateDirectories: true)
        try FileTools.write(Data(repeating: 1, count: 3_000_000), to: product.appendingPathComponent("tiles.img"))
        try FileTools.write(Data(repeating: 1, count: 2_000_000), to: bundle.appendingPathComponent("Info.xml"))
        XCTAssertTrue(drawn(LibraryScreen()).contains(Fmt.bytes(5_000_000)))
    }

    /// Deleting a map needs y or n. Another key leaves the question open.
    func testDeletingAMapAsksYesOrNo() async throws {
        let map = root.appendingPathComponent("kmap-2026.09-6300.img")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileTools.write(Data("img".utf8), to: map)
        let screen = LibraryScreen()
        _ = drawn(screen)
        _ = screen.handle(.char("d"), ctx: ctx)
        XCTAssertEqual(screen.footerHints.map(\.key), ["y", "n"])
        _ = screen.handle(.enter, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertTrue(FileTools.exists(map), "only y deletes")
        XCTAssertEqual(screen.footerHints.map(\.key), ["y", "n"], "other keys leave the question open")
        _ = screen.handle(.char("n"), ctx: ctx)
        XCTAssertTrue(FileTools.exists(map))
        XCTAssertNotEqual(screen.footerHints.map(\.key), ["y", "n"], "n closes the question")
        _ = screen.handle(.char("d"), ctx: ctx)
        if case .none = screen.handle(.esc, ctx: ctx) {} else { XCTFail("Esc answers no, not back") }
        XCTAssertNotEqual(screen.footerHints.map(\.key), ["y", "n"])
        XCTAssertTrue(FileTools.exists(map))
        _ = screen.handle(.char("d"), ctx: ctx)
        if case .quit = screen.handle(.ctrl("c"), ctx: ctx) {} else { XCTFail("^C quits from the question") }
        XCTAssertTrue(FileTools.exists(map))
        _ = screen.handle(.char("н"), ctx: ctx)
        XCTAssertFalse(FileTools.exists(map), "y on a Russian layout")
    }

    /// The lock is that of a build that writes into the folder.
    func testAMapIsNotDeletedDuringItsBuild() async throws {
        let folder = root.appendingPathComponent("2026-09-28_monaco", isDirectory: true)
        let map = folder.appendingPathComponent("kmap-2026.09-6300.img")
        Folders.ensure(folder)
        Folders.ensure(Paths.locks)
        try FileTools.write("img", to: map)
        var held = HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: folder))
        XCTAssertNotNil(held)
        let screen = LibraryScreen()
        _ = drawn(screen)
        _ = screen.handle(.char("d"), ctx: ctx)
        _ = screen.handle(.char("y"), ctx: ctx)
        XCTAssertTrue(FileTools.exists(map))
        XCTAssertTrue(screen.notice.isError)
        held = nil
        _ = screen.handle(.char("d"), ctx: ctx)
        _ = screen.handle(.char("y"), ctx: ctx)
        XCTAssertFalse(FileTools.exists(map))
    }
}
