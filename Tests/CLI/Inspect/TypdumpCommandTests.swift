import XCTest

@testable import kmap

final class TypdumpCommandTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-typdump-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testNoArgumentsAsksForOne() {
        XCTAssertEqual(TypdumpCommand(arguments: []).run(), 2)
        XCTAssertEqual(TypdumpCommand(arguments: ["--all"]).run(), 2, "flags alone name no file")
    }

    func testAFileThatIsNotThereIsAFailure() {
        XCTAssertEqual(TypdumpCommand(arguments: [directory.appendingPathComponent("nope.typ").path]).run(), 1)
    }

    func testSomethingThatIsNotATypIsRefused() throws {
        let url = directory.appendingPathComponent("plain.typ")
        try FileTools.write(Data(repeating: 0x41, count: 400), to: url)
        XCTAssertEqual(TypdumpCommand(arguments: [url.path]).run(), 1)
    }

    func testAShortFileIsRefusedRatherThanRead() throws {
        let url = directory.appendingPathComponent("short.typ")
        try FileTools.write(Data([0x00, 0x01]), to: url)
        XCTAssertEqual(TypdumpCommand(arguments: [url.path]).run(), 1)
    }

    private func run(_ arguments: [String]) -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let written = CLICapture.of { code = TypdumpCommand(arguments: arguments).run() }
        return (code, written.out, written.error)
    }

    /// A TYP without a family id works on a device.
    func testATypOfAMapIsReadWhateverItsFamily() throws {
        let map = try ImgFixture.container(
            [("MAPSTYLE", "TYP", ImgFixture.typBody(family: 0, product: 1, extra: 2000))],
            into: directory
        )
        let made = run([map.path])
        XCTAssertEqual(made.code, 0, made.error)
        XCTAssertTrue(made.out.hasPrefix(map.deletingPathExtension().lastPathComponent + ".typ\n"), made.out)
        XCTAssertTrue(made.out.contains("family 0"), made.out)
    }

    func testADamagedTypIsNotCalledAbsent() throws {
        let damaged = try ImgFixture.container([("M", "TYP", [UInt8](repeating: 0x41, count: 400))], into: directory)
        XCTAssertEqual(run([damaged.path]).error, t("not a TYP file — the GARMIN TYP signature is missing") + "\n")
        let none = try ImgFixture.container([("1", "TRE", [0])], into: directory)
        XCTAssertTrue(run([none.path]).error.hasSuffix(t("no TYP inside") + "\n"))
    }

    func testATypeThatIsNoHexNumberIsRefused() throws {
        let map = try ImgFixture.container(
            [("MAPSTYLE", "TYP", ImgFixture.typBody(family: 1, product: 1, extra: 2000))],
            into: directory
        )
        for type in ["zz", "-13", "0x"] {
            let made = run([map.path, "--type=" + type])
            XCTAssertEqual(made.code, CLIExit.refused, type)
            XCTAssertEqual(made.error, "--type=\(type) is not a hex type\n")
            XCTAssertEqual(made.out, "")
        }
        XCTAssertEqual(run([map.path, "--type=0X13"]).error, "", "either case")
    }
}
