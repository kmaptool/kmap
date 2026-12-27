import XCTest

@testable import kmap

final class ZipFileTests: XCTestCase {
    func testAnArchiveIsKnownByItsBeginningAndItsEnd() throws {
        let file = try scratchFolder().appendingPathComponent("x.zip"),
            whole = ZipFixture.archive([("x", Data(count: 200_000))])
        for (bytes, isWhole) in [
            (whole, true), (whole + Data("a comment".utf8), true), (ZipFixture.archive([("x", Data())]), true),
            (whole.dropLast(22), false), (whole.dropFirst(), false), (Data("<html>login</html>".utf8), false),
            (Data(), false)
        ] {
            try FileTools.write(bytes, to: file)
            XCTAssertEqual(ZipFile.isWhole(file), isWhole, "\(bytes.count)")
        }
        XCTAssertFalse(ZipFile.isWhole(file.appendingPathExtension("none")))
    }
}
