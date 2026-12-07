import Foundation

struct PackOptions {
    let recipe: BuildRecipe
    let launcher: MkgmapLauncher
    let map: MapOptions
    let warm: WarmStartPlan
    let logging: [String]
    let typ: URL?

    func arguments(
        mode: String,
        areaName: String,
        outputDir: URL,
        options: [String] = [],
        inputs: [URL]
    ) -> [String] {
        var launch: [String] = warm.options + logging
        launch += ["-Xmx\(recipe.heapGB)g", "-jar", launcher.jar.path, mode]
        launch += map.identity(areaName: areaName)
        launch.append("--output-dir=\(outputDir.path)")
        launch += options
        var arguments = launcher.java.command(launch)
        arguments += map.index()
        arguments += map.credits()
        arguments += self.inputs(addingTypTo: inputs).map(\.path)
        return arguments
    }

    func inputs(addingTypTo inputs: [URL]) -> [URL] {
        guard let typ, FileTools.exists(typ) else { return inputs }
        return inputs + [typ]
    }
}
