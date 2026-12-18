import Foundation

/// Marks a patched jar, under any name.
enum PatchMarker {
    static let name = "kmap-patch.properties"

    private static let versionKey = "patch-version:"
    private static let releaseKey = "class-release:"

    static func text(revision: String, release: Int?) -> String {
        "built-from: r\(revision)\n\(versionKey) \(MkgmapPatch.version)\n"
            + (release.map { "\(releaseKey) \($0)\n" } ?? "")
            + "option: --x-shape-clip-overlap\n"
            + "option: --x-line-draw-order\n"
            + "option: --x-shape-lift\n"
    }

    static func parse(_ text: String) -> PatchState {
        func number(_ key: String) -> Int? {
            text.split(whereSeparator: \.isNewline).first { $0.hasPrefix(key) }
                .flatMap { Int($0.dropFirst(key.count).trimmingCharacters(in: .whitespaces)) }
        }
        return PatchState(version: number(versionKey) ?? 1, release: number(releaseKey))
    }
}
