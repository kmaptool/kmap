import XCTest

@testable import kmap

final class RecoverResultViewTests: XCTestCase {
    func testTheWorstComeFirstTheMostSeenFirstAndTiesByCode() {
        let outcomes = [
            outcome(.line, 0x07, .singleWitness, witnesses: 1),
            outcome(.point, 0x2a00, .noRule, witnesses: 4),
            outcome(.area, 0x16, .resolved, witnesses: 90),
            outcome(.line, 0x0a, .noRule, witnesses: 4),
            outcome(.area, 0x0a, .noRule, witnesses: 4),
            outcome(.line, 0x02, .mixed, witnesses: 2),
            outcome(.area, 0x50, .noRule, witnesses: 9)
        ]
        let want = ["L2", "A50", "Aa", "La", "P2a00", "L7"]
        for order in [outcomes, outcomes.reversed(), outcomes.shuffled()] {
            XCTAssertEqual(
                RecoverResultView.leftAlone(order).map { "\($0.kind.rawValue)\(String($0.type, radix: 16))" },
                want
            )
        }
    }

    private func outcome(_ kind: ElementKind, _ type: Int, _ status: CodeStatus, witnesses: Int) -> CodeOutcome {
        CodeOutcome(
            kind: kind,
            type: type,
            witnesses: witnesses,
            elements: witnesses,
            unmatched: 0,
            ambiguous: 0,
            meaning: "",
            status: status
        )
    }
}
