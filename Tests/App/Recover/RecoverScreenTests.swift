import XCTest

@testable import kmap

@MainActor
final class RecoverScreenTests: ScreenTestCase {
    func testTheOfferOfARegionTakesTheKeys() async {
        let screen = screen()
        screen.run.report = report()
        screen.run.phase = .done
        screen.run.offering = RecoverQuestions.download([(region(), nil)])
        // The cursor starts on "not now".
        press(.enter, on: screen)
        XCTAssertNil(screen.run.offering)
        XCTAssertEqual(screen.run.phase, .done)
        XCTAssertFalse(screen.isSaved)
    }

    func testANoToTheFirstRegionCancels() async {
        let screen = screen()
        screen.run.offering = RecoverQuestions.download([(region(), nil)])
        press(.esc, on: screen)
        XCTAssertNil(screen.run.offering)
        XCTAssertEqual(screen.run.phase, .cancelled)
    }

    func testAYesDownloads() async throws {
        Folders.ensure(Paths.locks)
        let clearing = try XCTUnwrap(HeldLock(trying: CacheUseLock.file(elevation: false)))
        defer { withExtendedLifetime(clearing) {} }
        let screen = screen()
        screen.run.offering = RecoverQuestions.download([(region(), nil)])
        press(.right, .enter, on: screen)
        XCTAssertEqual(screen.run.phase, .downloading)
        if case .none = press(.esc, on: screen) {} else { XCTFail("Esc stops the work and stays") }
        await expectSettled { screen.run.phase == .cancelled }
    }

    func testASavedStyleIsNamedAndAnEditedOneIsKept() async throws {
        let typ = try TypLibrary.create(named: "recover-\(UUID().uuidString)")
        let name = typ.deletingPathExtension().lastPathComponent, before = try Data(contentsOf: typ)
        addTeardownBlock {
            for url in TypLibrary.contents() where url.lastPathComponent.hasPrefix(name) {
                FileTools.removeIfPresent(url)
            }
        }
        // The file is new, so all of it is the user's.
        let first = screen(typ)
        first.run.report = report()
        first.run.phase = .done
        press(.enter, on: first)
        XCTAssertTrue(first.isSaved)
        let kept = t("%@ has changes and is kept; the recovered style is saved as %@", name, name + "-2")
        XCTAssertEqual(first.notice.text, kept)
        XCTAssertEqual(try Data(contentsOf: typ), before)
        if case .pop = press(.esc, on: first) {} else { XCTFail("saved, so nothing to ask") }

        try FileTools.write("; recovered\n", to: typ)
        let second = screen(typ)
        second.run.report = report()
        second.run.phase = .done
        press(.enter, on: second)
        XCTAssertEqual(second.notice.text, t("the look of this map is saved in %@", name))
    }

    func testAnUnsavedStyleIsNotLeftUnasked() async {
        let screen = screen()
        screen.run.report = report()
        screen.run.phase = .done
        if case .none = press(.esc, on: screen) {} else { XCTFail("left on Esc") }
        XCTAssertNotNil(screen.leaving)
        press(.esc, on: screen)
        XCTAssertNil(screen.leaving, "Esc on the question stays")
        if case .none = press(.ctrl("c"), on: screen) {} else { XCTFail("quit on ^C") }
        if case .quit = press(.right, .enter, on: screen) {} else { XCTFail("a yes leaves") }
    }

    func testARefusedSaveIsShownUnderALongList() async {
        for (width, height) in [(80, 24), (110, 40)] {
            let screen = screen(URL(fileURLWithPath: "/nonexistent-dir/r18.txt"))
            var report = report()
            for i in 0..<60 {
                report.outcomes["L\(i)"] = CodeOutcome(
                    kind: .line,
                    type: i,
                    witnesses: 1,
                    elements: 1,
                    unmatched: 0,
                    ambiguous: 0,
                    meaning: "highway=x\(i)",
                    status: .noRule
                )
            }
            screen.run.report = report
            screen.run.phase = .done
            press(.enter, on: screen)
            XCTAssertFalse(screen.isSaved)
            XCTAssertTrue(screen.notice.isError)
            let said = String(screen.notice.text?.prefix(15) ?? "@@")
            XCTAssertTrue(drawn(screen, width: width, height: height).contains(said), "\(width)x\(height)")
        }
    }

    func testAFailureAfterAReportIsShownWithIt() async {
        let screen = screen()
        screen.run.report = report()
        screen.run.fail("no region left")
        let shown = drawn(screen)
        XCTAssertTrue(shown.contains("no region left"))
        XCTAssertTrue(shown.contains(tn("%d code(s) in this map", 0)))
    }

    private func screen(_ typ: URL = URL(fileURLWithPath: "/tmp/r18.txt")) -> RecoverScreen {
        RecoverScreen(img: URL(fileURLWithPath: "/tmp/x.img"), typ: typ)
    }

    private func region() -> Region {
        let box = BBox(minLon: 40, minLat: 40, maxLon: 41, maxLat: 41)
        return Region(id: "zz-test", name: "ZZ", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }

    private func report() -> RecoveryReport {
        var report = RecoveryReport()
        report.style = "; recovered\n"
        report.share = 0.4
        return report
    }
}
