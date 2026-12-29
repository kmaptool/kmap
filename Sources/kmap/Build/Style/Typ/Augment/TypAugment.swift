import Foundation

/// The TYP of a build from that of a style: the missing marks of kmap added, the woods over the
/// tints of settlements, only the day or the night drawing. The style is never changed.
enum TypAugment {
    /// For a copy made without a build.
    static var directory: URL {
        Paths.styles.appendingPathComponent("build-typ", isDirectory: true)
    }

    /// Nil without a TYP. For a style that cannot be changed the reason is in `refusal`.
    static func prepare(
        _ typURL: URL?,
        theme: TypTheme = .all,
        into destination: URL? = nil,
        rules: URL? = nil,
        liftingOpenGround: Bool = false
    ) -> AugmentedTyp? {
        guard let typURL, FileTools.exists(typURL) else { return nil }
        guard typURL.pathExtension.lowercased() == "txt" else {
            return CompiledTypCopy(typ: typURL, theme: theme).made(in: destination ?? directory)
        }
        guard let data = try? Data(contentsOf: typURL) else { return AugmentedTyp(url: typURL) }

        var copy = TypCopy(data)
        copy.keep(theme)
        let source = TypSource.parse(copy.text)
        copy.mark(in: source, rules: rules)
        copy.layWoodsOverTints()
        if liftingOpenGround { copy.liftOpenGround(in: source, rules: rules) }
        // A build always gets a copy. Else the original does where mkgmap reads it as kmap does.
        guard copy.isNeeded || destination != nil else { return AugmentedTyp(url: typURL, theme: copy.themeNote) }
        copy.appendSections(from: typURL, theme: theme)
        return copy.written(from: typURL, into: destination ?? directory)
    }
}
