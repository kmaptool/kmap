import XCTest

@testable import kmap

final class StockStyleTests: XCTestCase {
    /// The files of mkgmap.jar have its date, and an old folder is cleared away.
    func testAFolderFilledFromAnOldArchiveIsNotAbandoned() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("stock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent(".unpack-1/styles/default"), inner = old.appendingPathComponent("inc")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        for file in RuleFiles.drawing + ["inc/name"] { try FileTools.write(file, to: old.appendingPathComponent(file)) }
        for url in [inner, old] { try FileDates.setModified(url, to: Date().addingTimeInterval(-300 * 86_400)) }

        let folder = root.appendingPathComponent(".base-build-1A2B3C4D")
        try StockStyle.fill(folder, with: old)
        SharedStyles(directory: root).removeAbandoned()
        let files = RuleFiles(directory: folder)
        for file in RuleFiles.drawing + ["inc/name"] { XCTAssertEqual(files.text(file), file) }
    }
}
