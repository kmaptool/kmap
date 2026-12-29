import XCTest

@testable import kmap

final class StoppableCopyTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("filewrite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { [dir] in try? FileManager.default.removeItem(at: dir!) }
    }

    func testAStoppableCopyIsTheWholeTreeOrFails() throws {
        let source = dir.appendingPathComponent("a.gmap"), inner = source.appendingPathComponent("Product1")
        let content = Data((0..<20 << 20).map { UInt8(truncatingIfNeeded: $0 / 7) })
        Folders.ensure(inner)
        try FileTools.write(content, to: inner.appendingPathComponent("x.img"))
        try FileTools.write("", to: source.appendingPathComponent("info.xml"))
        let copy = dir.appendingPathComponent("b.gmap")
        try StoppableCopy.copy(source, to: copy, shouldStop: { false })
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("Product1/x.img")), content)
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("info.xml")), Data())
        XCTAssertThrowsError(try StoppableCopy.copy(source, to: copy, shouldStop: { false }), "it is there")
        var asked = 0
        let part = dir.appendingPathComponent("part")
        XCTAssertThrowsError(
            try StoppableCopy.copy(inner.appendingPathComponent("x.img"), to: part) {
                asked += 1
                return asked == 2
            }
        ) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(FileTools.size(of: part), 8 << 20)
    }
}
