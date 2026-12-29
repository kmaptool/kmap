import Foundation

struct StyleSnapshot: BuildStep {
    private static let tries = 3

    let context: BuildContext

    var folder: URL { workDirectory.appendingPathComponent("style", isDirectory: true) }

    private var choices: StyleChoices {
        StyleChoices(
            descriptions: recipe.descriptions,
            hidden: recipe.hidden,
            zoom: (recipe.zoomPlan, recipe.levels),
            cyrillic: recipe.speaksRussian
        )
    }

    /// The shared rules alone, so the split reads the ones this build compiles with.
    func prepareShared() async throws {
        // A person's own folder is compiled as it is, and warned of at the compile.
        if case .customDirectory = recipe.style.origin { return }
        try await StyleMaker(toolchain: toolchain).prepare(
            recipe.style,
            choices: choices,
            log: log,
            runner: control.makeRunner()
        )
    }

    /// Another build may swap the shared rules in between.
    func prepare() async throws {
        let choices = choices
        let styles = StyleMaker(toolchain: toolchain), runner = control.makeRunner()
        FileTools.removeIfPresent(folder)
        var missing: URL?
        for _ in 0..<Self.tries {
            try await styles.prepare(
                recipe.style,
                choices: choices,
                log: log,
                runner: runner
            )
            guard let shared = recipe.style.styleDirectory else { return }
            // mkgmap would compile its own style in silence.
            guard FileTools.exists(shared) else {
                if case .customDirectory = recipe.style.origin {
                    throw BuildError.styleFolderGone(PathText.display(shared))
                }
                missing = shared
                continue
            }
            missing = nil
            let expected = styles.marker(of: recipe.style, choices: choices)
            if try styles.snapshot(shared, to: folder, expecting: expected) { return }
            log.append("another build changed the shared style meanwhile — preparing it again")
        }
        // Rules that never came, as from an unreadable recover sheet, are gone, not changed.
        if let missing { throw BuildError.styleFolderGone(PathText.display(missing)) }
        throw BuildError.styleKeptChanging
    }
}
