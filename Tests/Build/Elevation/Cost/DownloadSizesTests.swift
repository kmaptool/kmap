import XCTest

@testable import kmap

final class DownloadSizesTests: XCTestCase {
    private struct NoAnswer: Error {}

    private func files(_ count: Int) -> [URL] { (0..<count).map { URL(fileURLWithPath: "/\($0)") } }

    private func number(_ file: URL) -> Int { Int(file.lastPathComponent) ?? -1 }

    func testEveryOneOfAFewFilesIsAsked() async {
        let total = await DownloadSizes { Int64($0.lastPathComponent) ?? 0 }.total(of: files(DownloadSizes.mostAsked))
        XCTAssertEqual(total, DownloadSize(bytes: 47 * 48 / 2, isExact: true, asked: 48))
        let none = await DownloadSizes { _ in throw NoAnswer() }.total(of: [])
        XCTAssertEqual(none, .zero)
    }

    /// A sample from the whole list.
    func testOfManyFilesASampleIsAsked() async {
        let asked = Locked<[Int]>([])
        let sizes = DownloadSizes { file in
            asked.withLock { $0.append(Int(file.lastPathComponent) ?? -1) }
            return 30
        }
        let total = await sizes.total(of: files(100))
        XCTAssertEqual(total, DownloadSize(bytes: 3000, isExact: false, asked: DownloadSizes.sampleSize))
        XCTAssertEqual(asked.withLock { $0 }.sorted(), (0..<16).map { $0 * 100 / 16 })
    }

    /// Up to the end of a list that is not much longer than the sample.
    func testTheSampleOfAGuessIsSpreadOverTheList() async {
        let asked = Locked<[Int]>([])
        let sizes = DownloadSizes { file in
            asked.withLock { $0.append(Int(file.lastPathComponent) ?? -1) }
            return 30
        }
        let guess = await sizes.guess(for: files(31)) { _ in false }
        XCTAssertEqual(guess, DownloadSize(bytes: 930, isExact: false, asked: DownloadSizes.sampleSize))
        XCTAssertEqual(asked.withLock { $0 }.sorted(), (0..<16).map { $0 * 31 / 16 })
    }

    func testAFileThatDoesNotAnswerIsTakenAsTheOthers() async {
        let some = await DownloadSizes { $0.lastPathComponent == "0" ? try { throw NoAnswer() }() : 10 }
            .total(of: files(4))
        XCTAssertEqual(some, DownloadSize(bytes: 40, isExact: false, asked: 3))
        let none = await DownloadSizes { _ in throw NoAnswer() }.total(of: files(4))
        XCTAssertNil(none)
    }

    func testAnAbsentFileOfAGuessIsOf0Bytes() async {
        let sizes = DownloadSizes { $0.lastPathComponent == "0" ? try { throw NoAnswer() }() : 20 }
        let guess = await sizes.guess(for: files(2)) { $0 is NoAnswer }
        XCTAssertEqual(guess, DownloadSize(bytes: 20, isExact: false, asked: 2))
    }

    /// A server may report any number.
    func testASizePastInt64IsNone() async {
        let sizes = DownloadSizes { _ in .max }
        let few = await sizes.total(of: files(2)), many = await sizes.total(of: files(100))
        XCTAssertNil(few)
        XCTAssertNil(many)
    }
}
