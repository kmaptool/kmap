import Foundation

/// A copy of a compiled TYP, unchanged, as text cannot be added to it. mkgmap writes its own file
/// beside the one it is given, which in the library would be a style.
struct CompiledTypCopy {
    let typ: URL
    let theme: TypTheme

    private var refusal: String {
        let what =
            theme == .all
            ? "kmap's repair marks cannot be added to it"
            : "kmap can neither drop its night colours nor add the repair marks"
        return "\(typ.lastPathComponent) is a compiled TYP, so \(what)"
            + " — import it again to decompile it, and it will work"
    }

    func made(in folder: URL) -> AugmentedTyp {
        let copy = folder.appendingPathComponent(typ.lastPathComponent)
        guard !copy.sameFile(as: typ) else { return AugmentedTyp(url: typ, refusal: refusal) }
        Folders.ensure(folder)
        FileTools.removeIfPresent(copy)
        do {
            try FileTools.copy(typ, to: copy)
        } catch {
            // The map is built without a TYP rather than with the user's file or a part of it.
            FileTools.removeIfPresent(copy)
            let why =
                "; it could not be copied for this build (\(ErrorWords.of(error))), so the map is built without it"
            return AugmentedTyp(url: copy, refusal: refusal + why)
        }
        return AugmentedTyp(url: copy, refusal: refusal)
    }
}
