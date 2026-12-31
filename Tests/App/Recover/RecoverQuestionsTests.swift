import XCTest

@testable import kmap

@MainActor
final class RecoverQuestionsTests: XCTestCase {
    private func region(_ id: String, _ name: String) -> Region {
        let box = BBox(minLon: 40, minLat: 40, maxLon: 41, maxLat: 41)
        return Region(id: id, name: name, parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }

    func testAnotherRegionIsOfferedWithTheCodesItMaySettle() async throws {
        let left = RecoveryRemainder(codes: 189, tooFew: 5, never: 3, mixed: 1, drawn: [])
        let question = RecoverQuestions.moreGround(region("zz-test", "ZZ"), size: 846 << 20, settling: 7, of: left)
        XCTAssertEqual(question.dialog.title, t("Download 1 more region?"))
        for number in ["9", "189", "7"] {
            XCTAssertTrue(question.dialog.body[0].contains(number), question.dialog.body[0])
        }
        XCTAssertEqual(question.dialog.detail.first?.label, "ZZ")
        XCTAssertEqual(question.dialog.detail.first?.value, "≈ " + Fmt.bytes(846 << 20))
        XCTAssertEqual(question.subject.map(\.id), ["zz-test"])
    }

    func testTheFirstRegionsAreNamedWithTheirSizes() async {
        let zz = region("zz-test", "ZZ"), yy = region("yy-test", "YY")
        let one = RecoverQuestions.download([(zz, nil)])
        XCTAssertEqual(one.dialog.title, t("Download a region?"))
        XCTAssertEqual(one.dialog.detail.first?.value, "…", "the server did not say")

        let both = RecoverQuestions.download([(zz, 846 << 20), (yy, 743 << 20)])
        XCTAssertEqual(both.dialog.title, tn("Download %d region(s)?", 2))
        XCTAssertEqual(both.dialog.detail.map(\.label), ["ZZ", "YY"])
        XCTAssertEqual(both.subject.map(\.id), ["zz-test", "yy-test"])
    }
}
