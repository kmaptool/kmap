import Foundation

extension BuildPipeline {
    /// In map units, for the far zooms. Smaller is more detail and slower. Goes with
    /// `LevelsProfile.demBands`.
    static let overviewDEMDistance = 424192

    static let packOnlyIndexOptions: Set<String> = ["--index", "--split-name-index"]

    /// The same on the compile and on the gmapsupp write, or the device reads 2 products. Without
    /// the code page the TYP loses every label that is not ASCII.
    func identityOptions(areaName: String) -> [String] {
        [
            "--family-id=\(recipe.familyID)",
            "--product-id=1",
            "--product-version=\(recipe.productVersion)",
            "--family-name=\(recipe.familyName)",
            "--series-name=\(recipe.seriesName)",
            "--area-name=\(areaName)",
            "--description=\(recipe.headerDescription)",
            "--code-page=\(recipe.codePage)"
        ]
    }

    /// Packs finished tiles under the identity they were compiled with.
    func combineArguments(
        java: JavaRuntime,
        mkgmap: URL,
        mode: String,
        areaName: String,
        outputDir: URL,
        options: [String] = [],
        inputs: [URL],
        typ: URL?
    ) -> [String] {
        // Reads the cache a compile left; this short run is not worth recording.
        let warm = JavaWarmStart.plan(java: java, jar: mkgmap, heapGB: recipe.heapGB, recording: false)
        var launch: [String] = warm.options + MkgmapFiles.option(in: workDirectory)
        launch += ["-Xmx\(recipe.heapGB)g", "-jar", mkgmap.path, mode]
        launch += identityOptions(areaName: areaName)
        launch.append("--output-dir=\(outputDir.path)")
        launch += options
        var arguments = java.command(launch)
        arguments += indexOptions()
        arguments += copyrightOption()
        arguments += combineInputs(inputs, typ: typ).map(\.path)
        return arguments
    }

    func combineInputs(_ inputs: [URL], typ: URL?) -> [URL] {
        guard let typ, FileTools.exists(typ) else { return inputs }
        return inputs + [typ]
    }

    /// Written per build, as 2 of its lines are about it. Empty where the file cannot be written.
    func copyrightOption() -> [String] {
        let url = workDirectory.appendingPathComponent("copyright.txt")
        let used = recipe.contours || recipe.demLayer ? demSourcesUsed() : []
        let text = recipe.copyrightLines(demSourcesUsed: used).joined(separator: "\n") + "\n"
        guard (try? FileTools.write(text, to: url)) != nil else {
            log.warn("could not write the attribution file — the map will carry mkgmap's own")
            return []
        }
        return ["--copyright-file=\(url.path)"]
    }

    static func handPicked() -> [MapElementKind: Set<Int>] {
        var out: [MapElementKind: Set<Int>] = [:]
        for entry in RuleReassignments.entries() {
            guard
                let kind = MapElementKind.allCases.first(where: {
                    $0.ruleFile == entry.file
                })
            else { continue }
            for line in entry.new {
                guard let code = RuleText.code(of: line, kind: kind) else {
                    continue
                }
                out[kind, default: []].insert(code)
            }
        }
        return out
    }

    func paletteSource() -> TypSource? {
        guard let url = recipe.style.typURL else { return nil }
        if url.pathExtension.lowercased() == "txt" { return TypSource.read(url) }
        guard let binary = try? TypBinary.read(url) else { return nil }
        return TypSource.parse(TypDecompiler.source(binary))
    }

    func ownCopy(_ typ: URL?) -> URL? {
        let ours = recipe.workDirectory.standardizedFileURL.path + "/"
        guard let typ, typ.pathExtension.lowercased() == "txt", typ.standardizedFileURL.path.hasPrefix(ours),
            typ.standardizedFileURL != recipe.style.typURL?.standardizedFileURL
        else { return nil }
        return typ
    }

    /// Twins only the roads the build's TYP copy draws.
    /// - Returns: the rules split, and the road numbers the TYP copy now leaves to a twin.
    func roadTwins(in rules: RuleFiles, typ: URL?) throws -> (rules: Int, roads: Set<Int>) {
        guard let typ = ownCopy(typ) else { return (0, []) }
        var roads: Set<Int> = []
        let split = try RoadTwins(
            finest: recipe.levels.finest,
            borrowing: StylePort.twinBorrowing(in: typ)
        ).apply(to: rules) { found, taken in
            let twins = TypAugment.twinRoads(in: typ, roads: found, taken: taken)
            roads = Set(twins.keys)
            return twins
        }
        return (split, split > 0 ? roads : [])
    }

    /// Through the parser, so headers and block ends count as mkgmap counts them.
    static func hatchedPolygonTypes(inSource text: String) -> [String] {
        TypSource.parse(text).sections
            .filter { $0.kind == .polygon && ($0.picture?.colours.contains(nil) ?? false) }
            .map { TypeMeaning.hex($0.code) }
    }

    /// The run that packs finished tiles needs these and no others.
    func indexOptions() -> [String] {
        guard recipe.searchIndex else { return [] }
        var options = ["--index", "--poi-address"]
        if recipe.splitNameIndex {
            options.append("--split-name-index")
        }

        // Most of the index, and nobody searches them by name.
        options.append("--poi-excl-index=0x2f12,0x6605,0x2f17")
        options.append("--location-autofill=is_in,nearest")
        if FileTools.exists(Paths.boundsData) {
            options.append("--bounds=\(Paths.boundsData.path)")
        }
        return options
    }

    func mkgmapOptions(
        name: String,
        outputDir: URL,
        tileCount: Int,
        gmapsupp: Bool = true,
        typ: URL? = nil,
        shapeLift: String? = nil,
        tiles: [BBox] = []
    ) throws -> [String] {
        var options: [String] = []
        /// The draw order is read from the rules mkgmap is given.
        let styleUsed = try compiledStyle(typ: typ)
        if let styleUsed { options.append("--style-file=\(styleUsed.path)") }

        options += identityOptions(areaName: name)
        options += [
            "--overview-mapname=\(recipe.overviewMapID)",
            // The id inside defaults to a constant, which would collide between 2 maps on 1 card.
            "--overview-mapnumber=\(recipe.overviewMapID)",
            "--overview-dem-dist=\(Self.overviewDEMDistance)",
            // Joins line fragments cut at subdivision borders, so there are fewer to paint.
            "--allow-reverse-merge",
            "--levels=\(recipe.levels.levels)",
            "--overview-levels=\(recipe.levels.overviewLevels)",
            "--output-dir=\(outputDir.path)",
            // More jobs than the heap can feed hold each other back. See compileJobs.
            "--max-jobs=\(Machine.compileJobs(tiles: tileCount, heapGB: recipe.heapGB, nodesPerTile: recipe.maxNodesPerTile))"
        ]
        if gmapsupp { options.append("--gmapsupp") }
        options += copyrightOption()

        if !recipe.effectiveNameTagList.isEmpty {
            options.append("--name-tag-list=\(recipe.effectiveNameTagList)")
        }
        if recipe.routable { options.append("--route") }
        // The index is built where the tiles are packed. The address options stay, as the tiles
        // carry what they find.
        options += indexOptions().filter { gmapsupp || !Self.packOnlyIndexOptions.contains($0) }
        // For the address search: receivers show no address on the card of the cursor.
        if recipe.writesHouseNumbers { options.append("--housenumbers") }

        if recipe.generateSea {
            if FileTools.exists(Paths.seaData) {
                // The coastline of an extract is cut at its border and never closes.
                options.append("--precomp-sea=\(Paths.seaData.path)")
                options.append("--generate-sea=multipolygon,land-tag=natural=land")
            } else {
                // `floodblocker` drops a sea with streets in it, which would flood the land.
                options.append(
                    "--generate-sea=multipolygon,extend-sea-sectors,close-gaps=6000,"
                        + "floodblocker,land-tag=natural=land"
                )
            }
        }

        // An unknown x- option is ignored in silence, and only a patched mkgmap has these.
        if toolchain.mkgmapIsPatched {
            options += patchedOptions(typ: typ, shapeLift: shapeLift, styleUsed: styleUsed)
            options += overviewWrapOption(tiles: tiles)
        }

        // The threshold is in units of the level, so a coarse level would lose far more ground.
        options.append("--polygon-size-limits=24:8, 18:0")
        options.append("--add-pois-to-areas")

        if recipe.demLayer {
            let paths = stageDEMCells()
            if paths.isEmpty {
                log.warn("DEM layer requested but no .hgt files were found — skipping it")
            } else {
                options += demOptions(paths, runIn: outputDir)
            }
        }

        return options
    }

    /// Fits the rules to what the TYP paints.
    func fit(_ mine: URL, typ: URL?) throws {
        let source = paletteSource(), rules = RuleFiles(directory: mine)
        // Unpainted, the receiver would draw its own marker.
        if source?.section(.point, FerrataEndPass.code) == nil {
            try FerrataEndRemoval().apply(to: rules)
        }
        // The fallback first: what neither number can paint goes quiet. A folder of the user's
        // keeps its numbers.
        let ownFolder = if case .customDirectory = recipe.style.origin { true } else { false }
        if !ownFolder || source != nil {
            try OldNumberFallback(palette: source).apply(to: rules, log: log)
        }
        if let source {
            // Any other TYP leaves the rest to the receiver on purpose.
            if source.lines.contains(where: {
                $0.trimmingCharacters(in: .whitespaces)
                    .hasSuffix(StylePort.forOurNumbers)
            }) {
                let quiet = try PaletteFilter(palette: source, chosen: BuildPipeline.handPicked())
                    .apply(to: rules, log: log)
                // A rule that could not be silenced is painted clear.
                if let copy = ownCopy(typ), let lines = quiet.left[.line], !lines.isEmpty {
                    if let cleared = TypAugment.paintClear(lines: lines, in: copy) {
                        if cleared > 0 {
                            log.append("\(cleared) line(s) painted clear: this palette draws nothing there")
                        }
                    } else {
                        log.warn(
                            "the TYP copy could not be written: the receiver draws \(lines.count) line(s) its own way"
                        )
                    }
                }
            }
        }
        try FerrataAsPath(painted: source?.drawn(.line) ?? []).apply(to: rules)
        let twinned = try roadTwins(in: rules, typ: typ)
        if twinned.rules > 0 { log.append("\(twinned.rules) road rule(s) drawn by a plain twin the cursor picks") }
        // An untwinned road would show under the line of the via ferrata.
        try FerrataAsPath(twinned: twinned.roads).apply(to: rules)
    }

    /// The middle of the gap: west of it the overview reads longitudes 360 deg further east, over
    /// the seam.
    func overviewWrapOption(tiles: [BBox]) -> [String] {
        guard let gap = LongitudeCircle.gapInside(tiles.map { ($0.minLon, $0.maxLon) }) else { return [] }
        return ["--x-overview-wrap=\(MapUnits.of((gap.west + gap.east) / 2))"]
    }

    func demOptions(_ cells: [URL], runIn outputDir: URL) -> [String] {
        var options = [
            Self.demOption(cells, runIn: outputDir),
            "--dem-dists=" + recipe.levels.demDists(oneArcSecond: hasOneArcSecondData),
            "--dem-interpolation=auto"
        ]
        if FileTools.exists(demPolygonFile) { options.append("--dem-poly=\(demPolygonFile.nativePath)") }
        return options
    }

    /// Fills on a clear ground: a bitmap with a colour `none`. Nothing for a compiled TYP.
    private func hatchedPolygonTypes(in typ: URL?) -> [String] {
        guard let typ, let text = TypSource.text(of: typ) else { return [] }
        return Self.hatchedPolygonTypes(inSource: text)
    }

    /// The snapshot fitted to the TYP, or the style itself where none could be taken.
    private func compiledStyle(typ: URL?) throws -> URL? {
        if let styleDir = recipe.style.styleDirectory, FileTools.exists(styleDir) {
            // mkgmap reads the style while it runs, and the shared one may be swapped.
            let mine = workDirectory.appendingPathComponent("style", isDirectory: true)
            // Taken and checked when the style was prepared; taken here only where not.
            if FileTools.exists(mine) || (try? styles.snapshot(styleDir, to: mine)) != nil {
                // A repair mark moved off a number the borrowed style draws takes its rules with
                // it.
                let moved = try RepairMarkMove(moves: repairMoves).apply(to: RuleFiles(directory: mine))
                if moved > 0 { log.append("\(moved) repair rule(s) moved with their mark") }
                try fit(mine, typ: typ)
                return mine
            } else {
                return styleDir
            }
        }
        return nil
    }

    private func patchedOptions(typ: URL?, shapeLift: String?, styleUsed: URL?) -> [String] {
        var options: [String] = []
        // As wide as the splitter delivers: a narrower band leaves the seam visible, a wider one
        // paints over a neighbour.
        options.append("--x-shape-clip-overlap=\(recipe.shapeOverlap)")
        // A receiver anchors a pattern to the box of the polygon, so clipped copies differ in
        // phase.
        let whole = hatchedPolygonTypes(in: typ)
        if !whole.isEmpty {
            options.append("--x-shape-clip-whole=" + whole.joined(separator: ","))
        }
        // A glade on a larger wood takes a number the TYP draws over the woods.
        if let shapeLift { options.append(shapeLift) }
        // Narrower, as land is opaque: enough for a receiver that clips a tile to its frame.
        let landBand = min(recipe.landOverlap, recipe.shapeOverlap)
        options.append("--x-shape-clip-exact=\(LandPass.type):\(landBand)")
        // Contours go with the shapes. Other lines stop at the frame, where routing is joined.
        options.append(
            "--x-line-clip-overlap="
                + ContourLines.types.joined(separator: ",")
        )
        // Lines cover each other in the order they are stored, so a river could cover a road. The
        // road rules give each type a rank.
        if let styleDir = styleUsed, let index = RuleSetIndex.read(styleDirectory: styleDir),
            let order = LineDrawOrder.option(
                in: index,
                overContours: recipe.contours ? ContourLines.codes : []
            )
        {
            options.append(order)
        }
        return options
    }
}
