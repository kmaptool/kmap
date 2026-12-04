import XCTest

@testable import kmap

class RuleTestCase: XCTestCase {
    private(set) var files = RuleFiles(directory: URL(fileURLWithPath: "/tmp"))
    let log = Log(showing: .debug)
    let english = StyleWords(cyrillic: false), russian = StyleWords(cyrillic: true)

    var warnings: [String] { log.snapshot().filter { $0.severity == .warn }.map(\.text) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        files = RuleFiles(
            directory: FileManager.default.temporaryDirectory
                .appendingPathComponent("kmap-rules-\(UUID().uuidString)", isDirectory: true)
        )
        try FileManager.default.createDirectory(
            at: files.url("inc"),
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: files.directory)
        try super.tearDownWithError()
    }

    func read(_ name: String) throws -> String { try XCTUnwrap(files.text(name), name) }

    /// Runs the pass twice: the second time changes nothing.
    func run(_ pass: any RulePass, on text: String, in name: String) throws -> String {
        try files.write(text, to: name)
        try pass.apply(to: files, log: log)
        let once = try read(name)
        try pass.apply(to: files, log: Log(showing: .error))
        XCTAssertEqual(try read(name), once, "a second run changed the file")
        return once
    }

    func hasCyrillic(_ text: String) -> Bool { text.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) } }

    func palette(points: [Int] = [], lines: [Int] = [], polygons: [Int] = []) -> TypSource {
        func sections(_ name: String, _ codes: [Int], _ picture: String) -> String {
            codes.map { "[_\(name)]\nType=\(TypeMeaning.hex($0))\n\(picture)\n[end]\n" }.joined()
        }
        let flat = "Xpm=\"0 0 1 0\"\n\"! c #60B020\""
        return TypSource.parse(
            "; -*- coding: UTF-8 -*-\n" + sections("polygon", polygons, flat) + sections("line", lines, flat)
                + sections("point", points, "DayXpm=\"1 1 1 1\"\n\"! c #000000\"\n\"!\"")
        )
    }
}
