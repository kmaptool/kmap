import XCTest

@testable import kmap

final class SideNamesTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("filewrite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { [dir] in try? FileManager.default.removeItem(at: dir!) }
    }

    func testACopyIsKnownByItsName() {
        let copy = SideNames.copy(of: dir.appendingPathComponent("map.img")).lastPathComponent
        XCTAssertTrue(copy.hasPrefix("map.img.") && SideNames.isCopy(copy), copy)
        for name in ["map.kmap-new", "map.img.mine.kmap-new", "map.img1a2b3c4d.kmap-new", "map.img.1a2b3c4d.new"] {
            XCTAssertFalse(SideNames.isCopy(name), name)
        }
    }
}
