import XCTest

@testable import kmap

final class LineFoldsTests: XCTestCase {
    private func unfolded(_ line: String, isClosed: Bool = false) -> String {
        var points = line.utf8.map { (lat: 44.0, lon: Double($0)) }
        LineFolds.remove(from: &points, isClosed: isClosed)
        return String(decoding: points.map { UInt8($0.lon) }, as: UTF8.self)
    }

    func testALineWithoutFoldsStays() {
        for line in ["", "a", "ab", "abc", "abcabd"] { XCTAssertEqual(unfolded(line), line) }
        XCTAssertEqual(unfolded("abca", isClosed: true), "abca")
    }

    func testAPartThereAndBackIsTakenOut() {
        XCTAssertEqual(unfolded("abcdcbe"), "abe")
        XCTAssertEqual(unfolded("abccbd"), "abd")
    }

    func testOneWithBranchesToo() {
        XCTAssertEqual(unfolded("abcdcecbf"), "abf")
    }

    func testALineThatIsOneFoldIsAPoint() {
        XCTAssertEqual(unfolded("aba"), "a")
        XCTAssertEqual(unfolded("abcba", isClosed: true), "a")
    }

    /// A closed line begins at any of its points.
    func testAFoldOverTheEndsOfAClosedLineIsTakenOut() {
        XCTAssertEqual(unfolded("yxabcaxy", isClosed: true), "abca")
        XCTAssertEqual(unfolded("yxabcaxy"), "yxabcaxy")
    }
}
