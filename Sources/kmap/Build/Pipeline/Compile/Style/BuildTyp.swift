import Foundation

/// The user's TYP is never written; the build writes a copy.
struct BuildTyp: BuildStep {
    let context: BuildContext

    func prepare() -> TypAugment.Result? {
        let typ = TypAugment.prepare(
            recipe.style.typURL,
            theme: recipe.theme,
            into: recipe.workDirectory.appendingPathComponent("typ", isDirectory: true),
            rules: recipe.style.styleDirectory,
            // Only the patched mkgmap types anything as the lifted copies.
            liftingOpenGround: toolchain.mkgmapIsPatched
        )
        guard let typ else { return nil }
        // A receiver reads names in the TYP's code page. mkgmap compiles a text TYP in the map's;
        // a compiled one keeps its own.
        if let info = TypInfo.read(typ.url), info.isBinary, let page = info.codePage, page != recipe.codePage {
            log.warn(
                "\(typ.url.lastPathComponent) is written in code page \(page), the map in"
                    + " \(recipe.codePage) — the device may show its names garbled"
            )
        }
        for added in typ.added { log.append("added to the TYP for this build: \(added)") }
        if let note = typ.theme { log.append("TYP: " + note) }
        if let refusal = typ.refusal { log.warn(refusal) }
        if typ.shapeLift != nil {
            log.append("TYP: open ground lying on a larger wood is drawn over it, for this build")
        }
        if typ.woodsLaidOver {
            log.append("TYP: woods drawn over the settlement tints, and those over open ground, for this build")
        }
        return typ
    }
}
