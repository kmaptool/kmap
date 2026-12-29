import Foundation

enum MapPalette {
    static func source(of style: MapStyle) -> TypSource? { source(at: style.typURL) }

    static func source(at url: URL?) -> TypSource? {
        guard let url else { return nil }
        if url.pathExtension.lowercased() == "txt" { return TypSource.read(url) }
        guard let binary = try? TypBinaryReader.read(url) else { return nil }
        return TypSource.parse(TypDecompiler.source(binary))
    }
}
