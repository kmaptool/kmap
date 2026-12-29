/// The code page for the names of a region.
enum RegionCodePage {
    /// Geofabrik ids of regions with Cyrillic names.
    private static let cyrillic: Set<String> = [
        "russia", "ukraine", "belarus", "bulgaria", "serbia", "macedonia",
        "montenegro", "kazakhstan", "kyrgyzstan", "mongolia", "tajikistan",
        "uzbekistan", "turkmenistan", "azerbaijan", "moldova", "abkhazia",
        "south-ossetia"
    ]

    /// By the ids of the region and its parents: that of a part may be of a city.
    static func suggested(for region: Region, in index: RegionIndex?) -> Int {
        let line = [region] + (index?.line(of: region.id) ?? [])
        if line.contains(where: { cyrillic.contains($0.id.lowercased()) }) { return CodePage.cyrillic }
        // Without an index, by the name of the country in the id.
        let id = region.id.lowercased()
        return cyrillic.contains(where: id.contains) ? CodePage.cyrillic : CodePage.westernEuropean
    }
}
