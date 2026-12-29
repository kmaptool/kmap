import XCTest

@testable import kmap

final class ExtractWaveTests: XCTestCase {
    private let names = ["3", "2", "1"].map { URL(fileURLWithPath: "/\($0)") }

    private func wave(_ answer: @escaping @Sendable (String) throws -> Void) async -> ExtractWave {
        await ExtractWave(names, timeout: 1) { url, _ in
            try answer(url.lastPathComponent)
            return RemoteInfo(finalURL: url, size: 1, ranges: .promised, lastModified: nil)
        }
    }

    func testTheNewestThatAnswersIsFound() async {
        let all = await wave { _ in }
        XCTAssertEqual(all.found?.standIn, "3")
        let older = await wave { if $0 == "3" { throw DownloadError.badStatus(404) } }
        XCTAssertEqual(older.found?.standIn, "2")
    }

    func testWhyNoneAnswersIsKept() async {
        let gone = await wave { _ in throw DownloadError.badStatus(404) }
        XCTAssertTrue(gone.found == nil && gone.allGone && !gone.isThrottled)
        let throttled = await wave { throw DownloadError.badStatus($0 == "1" ? 429 : 404) }
        XCTAssertTrue(throttled.found == nil && !throttled.allGone && throttled.isThrottled)
    }
}
