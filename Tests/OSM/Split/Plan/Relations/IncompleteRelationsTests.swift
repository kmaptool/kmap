import XCTest

@testable import kmap

final class IncompleteRelationsTests: XCTestCase {
    private func holding(_ relations: [Int64]) -> RelationRecord {
        var record = RelationRecord()
        record.memberRelations = relations
        return record
    }

    func testAMissingMemberReachesEveryHolderThroughACycle() {
        // 30 and 31 hold each other, and 30 a relation that is missing.
        let incomplete = IncompleteRelations(among: [
            30: holding([31, 99]), 31: holding([30]), 32: holding([31]), 33: holding([]), 34: holding([33])
        ])
        XCTAssertEqual((30...34).filter { incomplete.contains(Int64($0)) }, [30, 31, 32])
    }
}
