#if !os(Windows)
import XCTest

@testable import kmap

final class BuildFollowerTests: WholeBuildTestCase {
    override func tearDown() async throws {
        CLIOutput.begin(CLIOptions(), command: "test")
        try await super.tearDown()
    }

    private func follow(json: Bool) async -> (code: Int32, lines: [String]) {
        let pipeline = pipeline()
        var code: Int32 = -1
        let written = await CLICapture.awaiting {
            CLIOutput.begin(CLIOptions(json: json), command: "build")
            pipeline.start()
            code = await BuildFollower(pipeline: pipeline).follow()
        }
        XCTAssertEqual(written.error, "")
        return (code, written.out.split(separator: "\n").map(String.init))
    }

    func testABuildIsToldToItsLastLine() async throws {
        let made = await follow(json: false)
        XCTAssertEqual(made.code, 0, made.lines.joined(separator: "\n"))
        XCTAssertEqual(made.lines.first, "── \(StageID.preflight.title)")
        let out = folder.appendingPathComponent("out")
        let map = try XCTUnwrap(
            FolderListing.contents(of: out).flatMap { FolderListing.contents(of: $0, extension: "img") }.first
        )
        XCTAssertTrue(URL(fileURLWithPath: made.lines.last ?? "").sameFile(as: map.deletingLastPathComponent()))
        XCTAssertTrue(made.lines.dropLast().last?.hasPrefix(map.lastPathComponent + "  ") == true)
    }

    func testAStreamEndsWithTheWholeAndTheFilesOfTheMap() async throws {
        let made = await follow(json: true)
        let events = try made.lines.map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any], $0)
        }
        XCTAssertEqual(events.compactMap { $0["seq"] as? Int }, Array(1...events.count))
        XCTAssertEqual(events.dropLast().last?["overall"] as? Double, 1)
        let result = try XCTUnwrap(events.last?["data"] as? [String: Any])
        let output = try XCTUnwrap((result["outputs"] as? [[String: Any]])?.first)
        let path = try XCTUnwrap(output["path"] as? String)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path), path)
        XCTAssertEqual(result["destination"] as? String, URL(fileURLWithPath: path).deletingLastPathComponent().path)
        var told: [String: [String]] = [:]
        for event in events where event["event"] as? String == "stage" {
            told[event["stage"] as? String ?? "", default: []].append(event["status"] as? String ?? "")
        }
        XCTAssertFalse(told.values.filter { $0.last == "done" }.isEmpty)
        for (stage, statuses) in told where statuses.last == "done" {
            XCTAssertEqual(statuses.suffix(2), ["running", "done"], stage)
        }
    }
}
#endif
