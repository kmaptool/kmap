import XCTest

@testable import kmap

/// A test with a style in the library. The library is restored after it.
@MainActor
class LibraryStyleTestCase: ScreenTestCase {
    private(set) var library: URL!
    private(set) var style: MapStyle!

    var source: String { TypFixture.source }

    override func setUpWithError() throws {
        try super.setUpWithError()
        // On Linux `setUp` is nonisolated.
        try MainActor.assumeIsolated {
            let originals = TypKeptFiles.originalsDirectory()
            let before = Set((TypLibrary.contents() + TypLibrary.contents(in: originals)).map(\.lastPathComponent))
            addTeardownBlock {
                for url in TypLibrary.contents() + TypLibrary.contents(in: originals)
                where !before.contains(url.lastPathComponent) {
                    FileTools.removeIfPresent(url)
                }
            }
            library = try TypLibrary.adopt(source: source, named: "zz-screen-\(UUID().uuidString.prefix(8))")
            style = try XCTUnwrap(StyleCatalog.libraryStyle(at: library))
        }
    }

    func content() throws -> String { try String(contentsOf: library, encoding: .utf8) }

    /// As another program while a screen is open.
    func changeOutside(_ change: (String) -> String) throws {
        try FileTools.write(change(try content()), to: library)
    }
}
