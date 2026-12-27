import Foundation

extension TypAugment.Copy {
    /// Writes the copy beside the build and returns what was added to it.
    func written(from typURL: URL, into folder: URL) -> TypAugment.Result {
        let written = folder.appendingPathComponent(typURL.lastPathComponent)

        // The copy has the name of the original, so a style in the destination folder would be
        // overwritten by its own copy.
        guard written.standardizedFileURL != typURL.standardizedFileURL else {
            return TypAugment.Result(
                url: typURL,
                added: [],
                theme: themeNote,
                refusal: "\(typURL.lastPathComponent) sits where the build writes"
                    + " its own copy, so it is used as it is — kmap will not"
                    + " write over a TYP you own"
            )
        }

        Paths.ensure(folder)
        // Old copies in the shared folder: by the shared name, a theme would outlive its build. Not
        // where the style itself is in that folder.
        if folder != TypAugment.directory,
            !typURL.standardizedFileURL.path.hasPrefix(TypAugment.directory.standardizedFileURL.path)
        {
            FileTools.removeIfPresent(TypAugment.directory)
        }
        // As UTF-8 with the line for it: by its CodePage mkgmap would garble the Cyrillic of the
        // marks. A page kmap cannot read keeps its own bytes.
        let bytes = TypSource.bytesToWrite(text, declaring: true, byteForByte: byteForByte)
        do {
            try FileTools.write(bytes, to: written)
        } catch {
            return TypAugment.Result(
                url: typURL,
                added: [],
                theme: nil,
                refusal: "the build's copy of \(typURL.lastPathComponent) could not be written"
                    + " (\(ErrorWords.of(error))), so it is used as it is, without marks or theme"
            )
        }

        return TypAugment.Result(
            url: written,
            added: (addedAny ? marks.wanted : []).map { mark in
                let moved = marks.moved[mark.kind]?.first { $0.value == mark.code }
                return "\(TypeMeaning.hex(mark.code)) — \(mark.what)"
                    + (moved.map {
                        " (moved off \(TypeMeaning.hex($0.key)),"
                            + " which this style already uses)"
                    } ?? "")
            },
            theme: themeNote,
            refusal: nil,
            moved: marks.moved,
            woodsLaidOver: woodsLaidOver,
            shapeLift: lifted.shapeLift
        )
    }
}
