import Foundation

/// Paints clear the numbers without a picture that a rule still draws. The device would draw them
/// its own way.
enum ClearPaint {
    /// Lines and points only: an area without a place in the draw order is not drawn.
    /// - Returns: how many, nil where the copy could not be read or written.
    static func paint(_ numbers: [MapElementKind: Set<Int>], in typ: URL) -> Int? {
        guard let data = try? Data(contentsOf: typ) else { return nil }
        let read = TypText(decoding: [UInt8](data))
        let source = TypSource.parse(read.text)
        let sections = [MapElementKind.line, .point].flatMap { kind in
            (numbers[kind] ?? []).sorted().filter { source.section(kind, $0) == nil }
                .map { EmptySection.lines(kind, $0).joined(separator: "\n") }
        }
        guard !sections.isEmpty else { return 0 }
        var out = read.text
        if !out.hasSuffix("\n") { out += "\n" }
        out += "\n; Painted clear by kmap: this style draws nothing here.\n\n"
        out += sections.joined(separator: "\n\n") + "\n"
        let bytes = TypEncoder.bytes(of: out, declaring: true, byteForByte: read.byteForByte)
        guard (try? FileTools.write(bytes, to: typ)) != nil else { return nil }
        return sections.count
    }
}
