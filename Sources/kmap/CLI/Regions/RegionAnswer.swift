import Foundation

struct RegionAnswer {
    private static let idColumnFloor = 8

    let query: String
    let index: RegionIndex

    func give() -> Int32 {
        let (kind, regions) = RegionQuery.of(query, in: index)
        switch kind {
        case .search(let query) where regions.isEmpty:
            CLILog.line(t("nothing found for \"%@\"", query))
            CLIOutput.result(["in": .null, "regions": .array([])])
            return CLIExit.failed
        case .search: list(regions, in: nil, whole: regions.count == 1)
        case .roots: list(regions, in: nil)
        case .opened(let region):
            CLILog.line("\(index.breadcrumb(region.id))\n")
            list(regions, in: region)
        }
        return 0
    }

    private func list(_ regions: [Region], in parent: Region?, whole: Bool = false) {
        let idColumn = max(regions.map(\.id.count).max() ?? 0, Self.idColumnFloor)
        for region in regions {
            let mark = region.pbfURL == nil ? "  " : "· "
            let children = region.hasChildren ? "  (\(region.childIDs.count) sub-regions)" : ""
            CLILog.line("\(mark)\(region.id.padded(to: idColumn))  \(region.name)\(children)")
            if whole { describeGround(of: region) }
        }
        if regions.contains(where: \.hasChildren) {
            CLILog.line("\nOpen a region with sub-regions:  kmap regions <id>")
        }
        if regions.contains(where: { $0.pbfURL != nil }) {
            CLILog.line("Build one:  kmap build <id>")
        }
        CLIOutput.result(["in": .of(parent?.id), "regions": .array(regions.map(asData))])
    }

    private func describeGround(of region: Region) {
        for box in region.boxes {
            CLILog.line("    \(box.display)   \(box.demTileCount) cell(s)")
        }
        // A box per ring of the outline. For a region over 180 deg, 1 around all goes round the globe.
        if region.boxes.count > 1 {
            CLILog.line(
                "    \(region.demTileCount) cell(s) in all boxes"
                    + " — \(region.bbox.demTileCount) in 1 box around all pieces"
            )
        }
    }

    private func asData(_ region: Region) -> JSONValue {
        [
            "id": .string(region.id), "name": .string(region.name),
            "parent": .of(region.parentID),
            "downloadable": .bool(region.pbfURL != nil),
            "subRegions": .int(region.childIDs.count),
            "demCells": .int(region.demTileCount),
            "boxes": .array(region.boxes.map(BoxData.of))
        ]
    }
}
