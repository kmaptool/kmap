import Foundation

extension TypAugment {
    /// Paints lines and points clear in the TYP copy of a build: numbers without a picture
    /// that are drawn by rules that could not be silenced. A receiver would draw them its own way. An
    /// area missing from the draw order is not drawn anyway.
    /// - Returns: how many numbers were painted clear, nil where the copy could not be read or
    /// written.
    static func paintClear(_ numbers: [MapElementKind: Set<Int>], in typ: URL) -> Int? {
        guard let data = try? Data(contentsOf: typ) else { return nil }
        let (text, byteForByte) = TypSource.decoding([UInt8](data))
        let source = TypSource.parse(text)
        let sections = [MapElementKind.line, .point].flatMap { kind in
            (numbers[kind] ?? []).sorted().filter { source.section(kind, $0) == nil }
                .map { nothing(kind, $0).joined(separator: "\n") }
        }
        guard !sections.isEmpty else { return 0 }
        var out = text
        if !out.hasSuffix("\n") { out += "\n" }
        out += "\n; Painted clear by kmap: this style draws nothing here.\n\n"
        out += sections.joined(separator: "\n\n") + "\n"
        let bytes = TypSource.bytesToWrite(out, declaring: true, byteForByte: byteForByte)
        guard (try? FileTools.write(bytes, to: typ)) != nil else { return nil }
        return sections.count
    }
}
