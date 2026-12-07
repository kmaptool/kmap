import Foundation

enum MapPalette {
    static func source(of style: MapStyle) -> TypSource? {
        guard let url = style.typURL else { return nil }
        if url.pathExtension.lowercased() == "txt" { return TypSource.read(url) }
        guard let binary = try? TypBinary.read(url) else { return nil }
        return TypSource.parse(TypDecompiler.source(binary))
    }
}
