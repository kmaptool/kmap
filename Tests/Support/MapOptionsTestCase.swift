import XCTest

@testable import kmap

/// Map options of a small map without relief, and a folder to write into.
class MapOptionsTestCase: XCTestCase {
    var scratch: URL!

    let launcher = MkgmapLauncher(
        java: JavaRuntime(path: "/usr/bin/java", version: "21", options: []),
        jar: URL(fileURLWithPath: "/tools/mkgmap.jar")
    )

    override func setUpWithError() throws { scratch = try scratchFolder() }

    func context(_ change: (inout BuildRecipe) -> Void = { _ in }) -> BuildContext {
        PipelineFixture.context(workRoot: scratch) {
            $0.familyID = 6307
            $0.demLayer = false
            $0.contours = false
            $0.searchIndex = true
            change(&$0)
        }
    }

    func map(_ build: BuildContext) -> MapOptions {
        MapOptions(recipe: build.recipe, copyright: CopyrightFile(context: build, relief: Relief(build.recipe)).write())
    }

    func pack(_ build: BuildContext, typ: URL? = nil) -> PackOptions {
        PackOptions(
            recipe: build.recipe,
            launcher: launcher,
            map: map(build),
            warm: WarmStart(context: build, launcher: launcher).reading(),
            logging: MkgmapLogging.install(in: build.recipe.workDirectory),
            typ: typ
        )
    }

    func gmap(_ build: BuildContext, demCells: [URL] = []) -> GmapBundle {
        GmapBundle(context: build, launcher: launcher, pack: pack(build), demCells: demCells, buildRoot: scratch)
    }

    func compile(_ build: BuildContext) -> [String] {
        CompileOptions(
            recipe: build.recipe,
            patched: build.toolchain.mkgmapIsPatched,
            map: map(build),
            dem: [],
            typ: nil,
            rules: nil,
            outputDir: scratch,
            tiles: [build.recipe.coverage, build.recipe.coverage]
        )
        .all()
    }
}
