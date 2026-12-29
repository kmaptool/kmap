enum SearchIndexCheck {
    static func finding(in files: [ImgSubFile]) -> MapFinding {
        guard let index = files.first(where: { $0.ext.uppercased() == "MDR" }) else {
            return MapFinding(.warn, "search index", "no MDR — addresses and POIs are not searchable")
        }
        // The order of letters in the index. Without it a device looks for a non-Latin name in the wrong place.
        let hasOrder = files.contains { $0.ext.uppercased() == "SRT" }
        return MapFinding(
            hasOrder ? .ok : .warn,
            "search index",
            "MDR \(Fmt.bytes(Int64(index.size)))"
                + (hasOrder ? " + SRT" : ", but no SRT — sorting may misfile names")
                + " — on the device: Where To? > Addresses / POIs"
        )
    }
}
