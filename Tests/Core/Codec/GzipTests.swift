import XCTest

@testable import kmap

final class GzipTests: XCTestCase {
    private let text = Array(String(repeating: "-1015808_1048576;sea\n", count: 500).utf8)

    func testAFileIsRead() throws {
        XCTAssertEqual(try Gzip.contents(of: GzipFixture.file(text)), text)
    }

    func testTheFieldsOfTheHeaderAreSkipped() throws {
        let extra: [UInt8] = [3, 0, 1, 2, 3], name = Array("index.txt\0".utf8), comment = Array("x\0".utf8)
        for (flags, fields) in [
            (4, extra), (8, name), (16, comment), (2, [7, 7]), (30, extra + name + comment + [7, 7])
        ] {
            let file = GzipFixture.file(text, flags: UInt8(flags), fields: fields)
            XCTAssertEqual(try Gzip.contents(of: file), text, "\(flags)")
        }
    }

    func testAFileCutShortAnywhereIsRefused() {
        let file = GzipFixture.file(Array("sea".utf8), flags: 30, fields: [1, 0, 9, 65, 0, 66, 0, 7, 7])
        for length in 0..<file.count { XCTAssertThrowsError(try Gzip.contents(of: file.prefix(length)), "\(length)") }
    }

    /// Without the bound it would be allocated.
    func testALengthPastWhatDeflateCanHoldIsRefused() {
        var file = GzipFixture.file(text)
        file.replaceSubrange((file.count - 4)..., with: [255, 255, 255, 255])
        XCTAssertThrowsError(try Gzip.contents(of: file)) {
            guard case Deflate.Failure.corrupt = $0 else { return XCTFail("it was inflated: \($0)") }
        }
    }

    func testAnotherFormatIsRefused() {
        XCTAssertThrowsError(try Gzip.contents(of: Data(Deflate.deflate(text) ?? [])))
    }
}
