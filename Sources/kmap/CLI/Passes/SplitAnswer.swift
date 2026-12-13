import Foundation

struct SplitAnswer {
    let tiles: [SplitTile]
    let outputDir: String
    let seconds: Double

    func give() {
        var listed: [JSONValue] = []
        for tile in tiles {
            let minLat = MapUnits.degrees(tile.area.minLat), maxLat = MapUnits.degrees(tile.area.maxLat)
            let minLon = MapUnits.degrees(tile.area.minLon), maxLon = MapUnits.degrees(tile.area.maxLon)
            CLILog.line(
                String(
                    format: "%@  %.4f..%.4f / %.4f..%.4f  %d node(s)",
                    tile.mapID,
                    minLat,
                    maxLat,
                    minLon,
                    maxLon,
                    tile.nodes
                )
            )
            listed.append([
                "mapID": .string(tile.mapID), "nodes": .int(tile.nodes),
                "minLat": .double(minLat), "minLon": .double(minLon),
                "maxLat": .double(maxLat), "maxLon": .double(maxLon)
            ])
        }
        CLILog.line(String(format: "split in %.1f s", seconds))
        CLIOutput.result([
            "outputDir": .string(outputDir), "tiles": .array(listed), "seconds": .double(seconds)
        ])
    }
}
