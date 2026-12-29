import Foundation

struct CompileOptions {
    /// The index is built at packing. The address options stay: the tiles have what they find.
    private static let packOnly: Set<String> = ["--index", "--split-name-index"]

    let recipe: BuildRecipe
    let patched: Bool
    let map: MapOptions
    /// Empty without a DEM layer.
    let dem: [String]
    let typ: AugmentedTyp?
    let rules: URL?
    let outputDir: URL
    let tiles: [BBox]

    /// Through the parser, so headers and block ends count as for mkgmap.
    static func hatchedPolygons(inSource text: String) -> [String] {
        TypSource.parse(text).sections
            .filter { $0.kind == .polygon && ($0.picture?.colours.contains(nil) ?? false) }
            .map { TypeMeaning.hex($0.code) }
    }

    func all() -> [String] {
        let jobs = Workers.compileJobs(
            tiles: tiles.count,
            heapGB: recipe.heapGB,
            nodesPerTile: recipe.maxNodesPerTile
        )
        var options: [String] = []
        if let rules { options.append("--style-file=\(rules.path)") }
        options += map.identity(areaName: recipe.areaSlug)
        options += [
            "--overview-mapname=\(recipe.overviewMapID)",
            // The default id would collide between 2 maps on 1 card.
            "--overview-mapnumber=\(recipe.overviewMapID)",
            "--overview-dem-dist=\(DEMOptions.overviewDistance)",
            "--allow-reverse-merge",
            "--levels=\(recipe.levels.levels)",
            "--overview-levels=\(recipe.levels.overviewLevels)",
            "--output-dir=\(outputDir.path)",
            // More jobs than the heap feeds hold each other back.
            "--max-jobs=\(jobs)"
        ]
        options += map.credits()
        if !recipe.effectiveNameTagList.isEmpty { options.append("--name-tag-list=\(recipe.effectiveNameTagList)") }
        if recipe.routable { options.append("--route") }
        options += map.index().filter { !Self.packOnly.contains($0) }
        // Receivers show no address on the cursor's card.
        if recipe.writesHouseNumbers { options.append("--housenumbers") }
        if recipe.generateSea { options += sea() }
        // mkgmap ignores an unknown x- option in silence.
        if patched { options += patchedOnly() + MapOptions.overviewWrap(tiles: tiles) }
        // In units of the level, so a coarse level would lose more ground.
        options += ["--polygon-size-limits=24:8, 18:0", "--add-pois-to-areas"]
        options += dem
        return options
    }

    private func sea() -> [String] {
        guard DataPack.sea.isInstalled else {
            // `floodblocker` drops a sea with streets in it, which would flood the land.
            return [
                "--generate-sea=multipolygon,extend-sea-sectors,close-gaps=6000,floodblocker,land-tag=natural=land"
            ]
        }
        // An extract's coastline is cut at its border and never closes.
        return ["--precomp-sea=\(Paths.seaData.path)", "--generate-sea=multipolygon,land-tag=natural=land"]
    }

    private func patchedOnly() -> [String] {
        var options: [String] = []
        // As wide as the splitter delivers: wider paints over a neighbour.
        options.append("--x-shape-clip-overlap=\(recipe.shapeOverlap)")
        // A receiver anchors a pattern to the polygon's box, so clipped copies differ in phase.
        let whole = hatchedPolygons()
        if !whole.isEmpty {
            options.append("--x-shape-clip-whole=" + whole.joined(separator: ","))
        }
        // A glade on a larger wood takes a number the TYP draws over the woods.
        if let shapeLift = typ?.shapeLift { options.append(shapeLift) }
        // Narrower, as land is opaque: enough for a receiver that clips a tile to its frame.
        let landBand = min(recipe.landOverlap, recipe.shapeOverlap)
        options.append("--x-shape-clip-exact=\(LandPass.type):\(landBand)")
        // Contours go with the shapes. Other lines stop at the frame, where routing joins.
        options.append(
            "--x-line-clip-overlap="
                + ContourLines.types.joined(separator: ",")
        )
        // Lines cover each other in stored order, so a river could cover a road.
        if let rules, let index = RuleSetIndex.read(styleDirectory: rules),
            let order = LineDrawOrder.option(
                in: index,
                overContours: recipe.contours ? ContourLines.codes : []
            )
        {
            options.append(order)
        }
        return options
    }

    /// Fills on clear ground: a bitmap with colour `none`. None for a compiled TYP.
    private func hatchedPolygons() -> [String] {
        guard let typ, let text = TypText.read(typ.url)?.text else { return [] }
        return Self.hatchedPolygons(inSource: text)
    }
}
