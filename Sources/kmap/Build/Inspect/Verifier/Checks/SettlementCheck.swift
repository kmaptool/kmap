import Foundation

enum SettlementCheck {
    /// Stops the walk of the elements at the first settlement.
    private struct Found: Error {}

    /// Nil where the elements cannot be read.
    static func finding(of url: URL) -> MapFinding? {
        guard let isDrawn = try? isAnyDrawn(on: url) else { return nil }
        return isDrawn
            ? MapFinding(.ok, "settlements", "towns and villages are drawn")
            : MapFinding(
                .warn,
                "settlements",
                "none at any zoom — no city, town or village label; the style silenced the place rules"
            )
    }

    private static func isAnyDrawn(on url: URL) throws -> Bool {
        let world = [ImgGround(BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90))]
        for coarser in [false, true] {
            var found = false
            func stopOnceFound() throws { if found { throw Found() } }
            do {
                try ImgElements(img: url, grounds: world, extendedAreasAndPoints: false, coarserLevels: coarser)
                    .read(tick: stopOnceFound, tile: stopOnceFound) { kind, type, _ in
                        if kind == .point, GarminStandard.cityTypes.contains(type) { found = true }
                    }
            } catch is Found {}
            if found { return true }
        }
        return false
    }
}
