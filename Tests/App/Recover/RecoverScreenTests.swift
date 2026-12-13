import XCTest

@testable import kmap

/// Every test is `async`: Linux's test list cannot name a synchronous main-actor method.
@MainActor
final class RecoverScreenTests: XCTestCase {
    /// A run that left 9 of 189 codes unsure.
    private let left = RecoveryRemainder(codes: 189, tooFew: 5, never: 3, mixed: 1, drawn: [])

    private var region: Region {
        let box = BBox(minLon: 40, minLat: 40, maxLon: 41, maxLat: 41)
        return Region(id: "zz-test", name: "ZZ", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
    }

    private var thin: RecoveryReport {
        var out = report(share: 0.4)
        out.remainder = left
        return out
    }

    func testTheQuestionSaysWhyAndWhat() async throws {
        let screen = screen()
        screen.offering = RecoverQuestions.moreGround(region, size: 846 << 20, settling: 7, of: left)
        let more = try XCTUnwrap(screen.offering)
        XCTAssertEqual(more.dialog.title, t("Download 1 more region?"))
        for number in ["9", "189", "7"] { XCTAssertTrue(more.dialog.body[0].contains(number), more.dialog.body[0]) }
        XCTAssertEqual(more.dialog.detail.first?.label, "ZZ")
        XCTAssertEqual(more.dialog.detail.first?.value, "≈ " + Fmt.bytes(846 << 20))
        XCTAssertEqual(more.subject.map(\.id), ["zz-test"])

        let first = self.screen()
        first.offering = RecoverQuestions.download([(region, nil)])
        XCTAssertEqual(first.offering?.dialog.title, t("Download a region?"))
        XCTAssertEqual(first.offering?.dialog.detail.first?.value, "…", "the server did not say")

        let box = BBox(minLon: 42, minLat: 40, maxLon: 43, maxLat: 41)
        let other = Region(id: "yy-test", name: "YY", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
        let both = self.screen()
        both.offering = RecoverQuestions.download([(region, 846 << 20), (other, 743 << 20)])
        XCTAssertEqual(both.offering?.dialog.title, tn("Download %d region(s)?", 2))
        XCTAssertEqual(both.offering?.dialog.detail.map(\.label), ["ZZ", "YY"])
        XCTAssertEqual(both.offering?.subject.map(\.id), ["zz-test", "yy-test"])
    }

    func testARunThatDidNotLookOffersNoMore() async {
        let more = await RecoverScreen.groundToAdd(after: report(share: 0.4), index: RegionIndex())
        XCTAssertNil(more?.region.id)
    }

    func testARerunStartsItsStagesOver() async {
        let screen = screen()
        screen.progress.move(to: .deriving)
        screen.start(AppContext())
        XCTAssertEqual(screen.progress.snapshot.stage, .preparing)
        _ = screen.handle(.esc, ctx: AppContext())
    }

    func testDecliningMoreGroundKeepsTheResult() async {
        let ctx = AppContext()
        let screen = screen()
        screen.report = thin
        screen.phase = .done
        screen.offering = RecoverQuestions.moreGround(region, size: nil, settling: 7, of: left)
        // The cursor starts on "not now".
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNil(screen.offering)
        XCTAssertEqual(screen.phase, .done)
        XCTAssertTrue(screen.recovered)
    }

    func testASavedStyleIsNamedAndAnEditedOneIsKept() async throws {
        let typ = try TypLibrary.create(named: "recover-\(UUID().uuidString)"), ctx = AppContext()
        let name = typ.deletingPathExtension().lastPathComponent, before = try Data(contentsOf: typ)
        addTeardownBlock {
            for url in TypLibrary.contents() where url.lastPathComponent.hasPrefix(name) {
                FileTools.removeIfPresent(url)
            }
        }
        func saved() -> RecoverScreen {
            let screen = RecoverScreen(img: URL(fileURLWithPath: "/tmp/x.img"), typ: typ)
            screen.report = report(share: 0.4)
            screen.phase = .done
            _ = screen.handle(.enter, ctx: ctx)
            return screen
        }
        // Started from nothing, so all of it is the user's.
        let first = saved()
        XCTAssertTrue(first.saved)
        XCTAssertNil(first.asking)
        let kept = t("%@ has changes and is kept; the recovered style is saved as %@", name, name + "-2")
        XCTAssertEqual(first.message, kept)
        XCTAssertEqual(try Data(contentsOf: typ), before)
        try FileTools.write("; recovered\n", to: typ)
        XCTAssertEqual(saved().message, t("the look of this map is saved in %@", name))
    }

    func testDecliningTheFirstRegionCancels() async {
        let ctx = AppContext()
        let screen = screen()
        screen.offering = RecoverQuestions.download([(region, nil)])
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertNil(screen.offering)
        XCTAssertEqual(screen.phase, .cancelled)
    }

    func testAStoppedDownloadOfMoreGroundKeepsTheResult() async throws {
        let ctx = AppContext()
        Paths.ensure(Paths.locks)
        let clear = try XCTUnwrap(HeldLock(trying: CacheClearing.inUseLock(elevation: false)))
        let screen = screen()
        screen.report = thin
        screen.phase = .done
        screen.offering = RecoverQuestions.moreGround(region, size: nil, settling: 7, of: left)
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(screen.phase, .downloading)
        _ = screen.handle(.esc, ctx: ctx)
        for _ in 0..<100 where screen.phase == .downloading { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(screen.phase, .done)
        XCTAssertTrue(screen.recovered)
        withExtendedLifetime(clear) {}
    }

    func testATroubleAfterAResultIsSaidBesideIt() async {
        let screen = screen()
        screen.report = report(share: 0.4)
        screen.fail(RecoverRunBroke())
        XCTAssertEqual(screen.phase, .done)
        XCTAssertNotNil(screen.message)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertNil(screen.failure)
        screen.fail(saying: "no region left")
        XCTAssertEqual(screen.phase, .done)
        XCTAssertEqual(screen.message, "no region left")
        XCTAssertTrue(screen.messageIsError)

        let first = self.screen()
        first.fail(RecoverRunBroke())
        XCTAssertEqual(first.phase, .failed)
        XCTAssertNotNil(first.failure)
    }

    func testStoppingWhileACacheClearRunsCancels() async throws {
        let ctx = AppContext()
        Paths.ensure(Paths.locks)
        let clear = try XCTUnwrap(HeldLock(trying: CacheClearing.inUseLock(elevation: false)))
        XCTAssertEqual(clear.isHeld, true)
        let screen = RecoverScreen(img: URL(fileURLWithPath: "/tmp/x.img"), typ: URL(fileURLWithPath: "/tmp/r18.txt"))
        let box = BBox(minLon: 40, minLat: 40, maxLon: 41, maxLat: 41)
        screen.download([Region(id: "zz-test", name: "ZZ", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])], ctx)
        _ = screen.handle(.esc, ctx: ctx)
        for _ in 0..<100 where screen.phase == .downloading { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(screen.phase, .cancelled)
        withExtendedLifetime(clear) {}
    }

    private func screen() -> RecoverScreen {
        RecoverScreen(img: URL(fileURLWithPath: "/tmp/x.img"), typ: URL(fileURLWithPath: "/tmp/r18.txt"))
    }

    private func report(share: Double) -> RecoveryReport {
        var report = RecoveryReport()
        report.style = "; recovered\n"
        report.share = share
        return report
    }
}
