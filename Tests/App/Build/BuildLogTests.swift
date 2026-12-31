import XCTest

@testable import kmap

final class BuildLogTests: XCTestCase {
    private func log(_ count: Int) -> Log {
        let log = Log(showing: .debug)
        for i in 0..<count { log.append("line \(i)") }
        return log
    }

    func testTheLinesOnScreenStayAsNewOnesCome() {
        var place = BuildLog()
        let log = log(50)
        _ = place.lines(of: log, height: 10)
        place.move(by: 5)
        _ = place.lines(of: log, height: 10)
        log.append("one more")
        _ = place.lines(of: log, height: 10)
        XCTAssertEqual(place.scroll, 6)
    }

    func testTheLastLineIsFollowed() {
        var place = BuildLog()
        let log = log(50)
        _ = place.lines(of: log, height: 10)
        log.append("one more")
        XCTAssertEqual(place.lines(of: log, height: 10).last?.text, "one more")
        XCTAssertEqual(place.scroll, 0)
    }

    func testTheEndsAreTheFirstAndTheLastLine() {
        var place = BuildLog()
        let log = log(50)
        place.goToStart()
        _ = place.lines(of: log, height: 10)
        XCTAssertEqual(place.scroll, 40)
        place.goToEnd()
        place.move(by: -3)
        XCTAssertEqual(place.scroll, 0)
    }

    func testTheDetailIsShownOnlyWhereItIsAsked() {
        var place = BuildLog()
        let log = log(1)
        log.debug("detail")
        XCTAssertEqual(place.lines(of: log, height: 10).count, 1)
        place.toggleDetail()
        XCTAssertEqual(place.lines(of: log, height: 10).count, 2)
    }
}
