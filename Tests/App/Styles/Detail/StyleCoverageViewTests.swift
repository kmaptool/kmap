import XCTest

@testable import kmap

final class StyleCoverageViewTests: XCTestCase {
    private func rows(width: Int) throws -> [String] {
        let folder = try scratchFolder()
        let codes = (1...20).map { "highway=v\($0) [0x\(String($0, radix: 16)) resolution 24]" }
        try FileTools.write(codes.joined(separator: "\n") + "\n", to: folder.appendingPathComponent("lines"))
        let sections = (15...40).map { "[_line]\nType=0x\(String($0, radix: 16))\nLineWidth=1\n[end]" }
        let document = StyleDocument(
            style: .placeholder,
            availability: .source,
            source: TypSource.parse(sections.joined(separator: "\n")),
            rules: RuleSetIndex.read(styleDirectory: folder),
            sourceURL: nil
        )
        let surface = Surface()
        surface.resize(width, 8)
        _ = StyleCoverageView(document: document, theme: Theme())
            .draw(into: surface, rect: Rect(x: 0, y: 0, w: width, h: 8), y: 0)
        return surface.asText().split(separator: "\n").map(String.init)
    }

    func testTheCountsOfARowDoNotOverlap() throws {
        let left = t("%d of %d styled", 6, 20) + "  " + tn("%d fall back to the device", 14)
        let right = tn("%d styled but never emitted", 20)
        XCTAssertTrue(try rows(width: 110).contains { $0.contains(left + "  ") && $0.hasSuffix(right) })
        for width in 60...110 {
            let row = try XCTUnwrap(rows(width: width).first { $0.contains(left) }, "\(width)")
            let rest = try XCTUnwrap(row.components(separatedBy: left).last)
            XCTAssertTrue(rest.isEmpty || rest.hasPrefix("  "), row)
        }
    }
}
