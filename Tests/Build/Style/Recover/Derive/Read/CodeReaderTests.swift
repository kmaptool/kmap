import XCTest

@testable import kmap

final class CodeReaderTests: DeriveTestCase {
    func testARuleConditionIsReadAgainstTheTags() throws {
        let big = try XCTUnwrap(
            DefaultRuleLine(
                file: "points",
                text: "place=town & population >  69999 & name=* [0x0600 resolution 17]"
            )
        )
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "5000", "name": "A"]), false)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "80000", "name": "A"]), true)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "many", "name": "A"]), false)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "75000 (2010)", "name": "A"]), true)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "75000;76000", "name": "A"]), true)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "~75000", "name": "A"]), true)
        XCTAssertEqual(big.holds(for: ["place": "town", "population": "c. 75000", "name": "A"]), false)
        let either = try XCTUnwrap(DefaultRuleLine(file: "lines", text: "(a=b | c=d) [0x01 resolution 20]"))
        XCTAssertNil(either.holds(for: ["a": "b"]))
    }

    func testAreasAlongTheCoastWitnessNothing() {
        var seed: Int64 = 0
        let report = derive(["A3d": forCode(.area, 0x3d, seed: &seed, [(["natural": "coastline"], 20)])])
        XCTAssertFalse(report.sheet.contains("coastline"), report.sheet)
        XCTAssertFalse(report.sheet.contains("natural=land"), report.sheet)
    }

    func testARuleThatAlsoActsIsStillFoundByItsTag() {
        var seed: Int64 = 0
        let report = derive([
            "L11518": forCode(
                .line,
                0x11518,
                seed: &seed,
                [(["natural": "cliff"], 300)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - natural=cliff {name '${name}'} [0x2b resolution 22]
            + natural=cliff {name '${name}'} [0x11518 resolution 22]
            """,
            "re-aimed, not written again as a rule we supposedly lacked"
        )
    }

    func testATypeLineThatOpensWithActionsIsStillPartOfItsRule() {
        var seed: Int64 = 0
        let report = derive([
            "L1207": forCode(
                .line,
                0x1207,
                seed: &seed,
                [(["barrier": "gate"], 200)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - (barrier=gate | barrier=bollard) & kmap:on=path
            -     {add name='${barrier}'} [0x3200 resolution 24]
            + (barrier=gate | barrier=bollard) & kmap:on=path
            +     {add name='${barrier}'} [0x1207 resolution 24]
            """
        )
    }

    func testACodeTheRulesAlreadyEmitIsNotForeign() {
        var seed: Int64 = 0
        let report = derive([
            "L2": forCode(
                .line,
                0x02,
                seed: &seed,
                [(["highway": "trunk"], 50)]
            )
        ])
        XCTAssertEqual(report.outcomes["L2"]?.status, .resolved)
        // Examined, not waved through: a default code number is no promise the foreign style means
        // the same.
        XCTAssertEqual(
            report.outcomes["L2"]?.meaning,
            "highway=trunk ×50 — a default code too"
        )
        XCTAssertEqual(report.sheet, "")
    }

    func testNoEvidenceSaysSo() {
        let report = derive(["P6404": CodeEvidence(kind: .point, type: 0x6404)])
        XCTAssertEqual(report.outcomes["P6404"]?.status, .noEvidence)
    }

    func testTagsSharingAFirstRuleShareTheRulesTheCodeLeads() throws {
        try FileTools.write(
            """
            (waterway=stream | waterway=drain | waterway=ditch) & intermittent=yes [0x26 resolution 22]
            waterway=stream [0x18 resolution 22]
            waterway=drain [0x34 resolution 22]
            waterway=ditch [0x35 resolution 22]
            """,
            to: folder.appendingPathComponent("lines")
        )
        let rules = DefaultRuleBook.load(from: folder)
        var seed: Int64 = 0
        let code = forCode(
            .line,
            0x1f,
            seed: &seed,
            [
                (["waterway": "stream"], 20),
                (["waterway": "drain"], 5),
                (["waterway": "ditch"], 1)
            ]
        )
        var report = RecoveryReport()
        let read = try XCTUnwrap(
            try CodeReader(rules: rules).read(Evidence(codes: ["L1F": code]), into: &report).first
        )
        func texts(_ entry: CodeReading) -> [String] {
            entry.buckets.values.first?.lines.map(\.text) ?? []
        }
        XCTAssertEqual(read.buckets.count, 1)
        XCTAssertEqual(texts(read).count, 2, "the stream's own: \(texts(read))")

        let leads = read.widened(rules: rules, tagLeader: [:])
        XCTAssertTrue(texts(leads).contains { $0.hasPrefix("waterway=drain [0x34") }, "\(texts(leads))")
        XCTAssertFalse(texts(leads).contains { $0.hasPrefix("waterway=ditch") }, "\(texts(leads))")
        XCTAssertEqual(texts(leads).count, 3)

        let drain = "\(ElementKind.line.rawValue)@waterway=drain"
        let follows = read.widened(rules: rules, tagLeader: [drain: 50])
        XCTAssertEqual(texts(follows).count, 2, "another code draws the drains: \(texts(follows))")
    }

    func testARaisedStopThrowsRatherThanReturningAPartReading() throws {
        let rules = try MiniRuleBook.load()
        let stop = StopFlag()
        stop.raise()
        var report = RecoveryReport()
        XCTAssertThrowsError(
            try CodeReader(rules: rules, stop: stop).read(evidence(witnesses: 10000), into: &report)
        ) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    func testWithTheStopDownEveryCodeIsRead() throws {
        let rules = try MiniRuleBook.load()
        var report = RecoveryReport()
        let read = try CodeReader(rules: rules).read(evidence(witnesses: 10000), into: &report)
        XCTAssertEqual(read.first?.meant, 10000)
    }

    func testARaisedStopEndsACodeBetweenItsWitnesses() throws {
        let stop = StopFlag()
        stop.raise()
        let code = try XCTUnwrap(evidence(witnesses: 10000).codes["L30"])
        let read = CodeReader(rules: try MiniRuleBook.load(), stop: stop).reading("L30", code)
        XCTAssertNil(read.reading)
        XCTAssertNil(read.outcome)
    }

    private func evidence(witnesses: Int) -> Evidence {
        var code = CodeEvidence(kind: .line, type: 0x30)
        for id in 1...witnesses { code.sources[Int64(id)] = ["highway": "path"] }
        return Evidence(codes: ["L30": code])
    }
}
