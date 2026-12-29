import XCTest

@testable import kmap

final class CompiledTypCopyTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("augment-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    private func write(_ text: String, as name: String = "style.txt") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileTools.write(text, to: url)
        return url
    }

    func testACompiledTypIsCopiedBesideTheBuildAndSaysWhy() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("compiled-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let own = folder.appendingPathComponent("mine", isDirectory: true)
        let build = folder.appendingPathComponent("build", isDirectory: true)
        Folders.ensure(own)
        let typ = own.appendingPathComponent("style.typ")
        try FileTools.write(Data([1, 2, 3]), to: typ)

        let result = CompiledTypCopy(typ: typ, theme: .day).made(in: build)

        XCTAssertEqual(result.url, build.appendingPathComponent("style.typ"))
        XCTAssertEqual(try Data(contentsOf: result.url), Data([1, 2, 3]))
        XCTAssertTrue(result.refusal?.contains("drop its night colours") == true, result.refusal ?? "")
        XCTAssertEqual(result.added, [])
    }

    /// There is no text to append to.
    func testACompiledTypIsBuiltWithAnywayAndTheReasonIsGiven() throws {
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = 1
        let url = folder.appendingPathComponent("compiled.typ")
        try FileTools.write(Data(bytes), to: url)

        let build = folder.appendingPathComponent("build-typ", isDirectory: true)
        let result = try XCTUnwrap(TypAugment.prepare(url, into: build))
        // mkgmap writes its own copy beside the file, which in the user's folder would be another
        // style.
        XCTAssertEqual(result.url, build.appendingPathComponent("compiled.typ"), "it must still be built with")
        XCTAssertEqual(try Data(contentsOf: result.url), Data(bytes))
        XCTAssertEqual(result.added, [])
        let refusal = try XCTUnwrap(result.refusal)
        XCTAssertTrue(refusal.contains("import"), refusal)
    }
}
