import XCTest

@testable import kmap

class PortTestCase: XCTestCase {
    let ladder = """
        ; -*- coding: UTF-8 -*-
        [_line]
        Type=0x11f14
        Xpm="0 0 2 0"
        "! c #E17272"
        "# c #606060"
        LineWidth=6
        BorderWidth=2
        String=0x04,Highway
        [end]

        [_line]
        Type=0x10e0b
        Xpm="0 0 2 0"
        "! c #E17272"
        "# c #606060"
        LineWidth=1
        BorderWidth=1
        String=0x04,Highway
        [end]
        """

    func block(_ text: String, code: Int) -> [String] {
        let lines = text.components(separatedBy: "\n")
        guard let at = lines.firstIndex(of: String(format: "Type=0x%02x", code)),
            let end = lines[at...].firstIndex(of: "[end]")
        else { return [] }
        return Array(lines[at..<end])
    }

    func index(
        lines: String = "",
        polygons: String = "",
        points: String = ""
    ) throws -> RuleSetIndex {
        try XCTUnwrap(RuleSetIndex.read(styleDirectory: folder(lines: lines, polygons: polygons, points: points)))
    }

    func folder(lines: String = "", polygons: String = "", points: String = "") throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("port-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        for (name, text) in [("lines", lines), ("polygons", polygons), ("points", points)]
        where !text.isEmpty {
            try text.write(
                to: dir.appendingPathComponent(name),
                atomically: true,
                encoding: .utf8
            )
        }
        return dir
    }
}
