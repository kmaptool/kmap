import XCTest

@testable import kmap

final class RunEditTests: XCTestCase {
    private let run = NodeRun((1...5).map { PBFNode(id: $0, lat: 1, lon: 1, tags: [("ref", "\($0)")]) })

    private func edited(_ changes: [(at: Int, tags: [(String, String)]?)]) -> [String]? {
        var edit = RunEdit(run)
        for (at, tags) in changes {
            edit.open(at, tags: tags)
            edit.out.append(run.rows[at].id + 100, 1, 1)
        }
        return edit.finish().map { out in
            out.rows.indices.map { at in
                "\(out.rows[at].id)" + out.pairs(at: at).map { " \($0.0)=\($0.1)" }.joined()
            }
        }
    }

    func testTheElementsAroundTheChangedOnesAreKept() {
        XCTAssertNil(edited([]))
        XCTAssertEqual(
            edited([(1, nil), (3, [("name", "A")])]),
            ["1 ref=1", "102 ref=2", "3 ref=3", "104 name=A", "5 ref=5"]
        )
        XCTAssertEqual(
            edited([(0, []), (4, nil)]),
            ["101", "2 ref=2", "3 ref=3", "4 ref=4", "105 ref=5"]
        )
    }

    func testATagIsSetInsteadOfThoseWithItsKey() throws {
        let run = NodeRun((1...3).map { PBFNode(id: $0, lat: 1, lon: 1, tags: [("a", "1"), ("b", "2"), ("a", "3")]) })
        var edit = RunEdit(run)
        edit.open(1, tags: nil)
        edit.set("a", "4")
        edit.set("c", "5")
        edit.set("c", "6")
        edit.out.append(2, 1, 1)
        let out = try XCTUnwrap(edit.finish())
        XCTAssertEqual(
            (0..<3).map { at in out.pairs(at: at).map { "\($0.0)\($0.1)" } },
            [["a1", "b2", "a3"], ["b2", "a4", "c6"], ["a1", "b2", "a3"]]
        )
    }
}
