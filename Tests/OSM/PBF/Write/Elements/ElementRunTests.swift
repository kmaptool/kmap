import XCTest

@testable import kmap

final class ElementRunTests: XCTestCase {
    private let strings = ["", "name", "a", "b"]

    private func check<Run: ElementRun>(_ run: Run, _ describe: (Run, Int) -> String) {
        for low in 0...run.count {
            for high in low...run.count {
                var out = Run()
                out.strings = run.strings
                // After another element, so that the ends are shifted.
                out.append(run, 1..<2)
                out.append(run, low..<high)
                let expected = [1] + Array(low..<high)
                XCTAssertEqual(out.rows.indices.map { describe(out, $0) }, expected.map { describe(run, $0) })
            }
        }
    }

    func testAStretchOfNodesKeepsTheirTags() {
        var run = NodeRun()
        run.strings = strings
        for (id, tags) in [(1, [1, 2]), (2, []), (3, [1, 3, 0, 2]), (4, [])] as [(Int64, [Int32])] {
            run.tags += tags
            run.append(id, Double(id), -Double(id))
        }
        check(run) { "\($0.rows[$1].id) \($0.rows[$1].lat) \($0.rows[$1].lon) \($0.pairs(at: $1))" }
    }

    func testAStretchOfWaysKeepsTheirRefsAndTags() {
        var run = WayRun()
        run.strings = strings
        for (id, refs, tags) in [(1, [5, 6], [1, 2]), (2, [], []), (3, [7], [1, 3]), (4, [8, 9, 8], [])]
            as [(Int64, [Int64], [Int32])]
        {
            run.tags += tags
            run.append(id, refs[...])
        }
        check(run) { "\($0.rows[$1].id) \($0.refs[$0.refRange(at: $1)]) \($0.pairs(at: $1))" }
    }

    func testAStretchOfRelationsKeepsTheirMembersAndTags() {
        var run = RelationRun()
        run.strings = strings
        for (id, members, tags) in [(1, 2, [1, 2]), (2, 0, []), (3, 1, [1, 3])] as [(Int64, Int64, [Int32])] {
            for ref in 0..<members { run.members.append(MemberRow(kind: 1, role: Int32(ref), ref: id * 10 + ref)) }
            run.tags += tags
            run.append(id)
        }
        check(run) { "\($0.rows[$1].id) \($0.members[$0.memberRange(at: $1)].map(\.ref)) \($0.pairs(at: $1))" }
    }

    func testAnAddedTagBelongsToTheNextElement() {
        var run = NodeRun()
        run.strings = strings
        run.append(1, 0, 0)
        run.add("ref", "7")
        run.append(2, 0, 0)
        XCTAssertTrue(run.pairs(at: 0).isEmpty)
        XCTAssertEqual(run.pairs(at: 1).map { [$0.0, $0.1] }, [["ref", "7"]])
    }
}
