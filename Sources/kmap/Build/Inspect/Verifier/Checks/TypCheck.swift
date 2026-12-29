import Foundation

enum TypCheck {
    static func finding(of url: URL, files: [ImgSubFile]) -> MapFinding {
        guard let typ = ImgTyp.identity(in: url, files: files) else {
            return MapFinding(.warn, "TYP", "none embedded — the device picks its own colours")
        }
        let fits = MapFinding(.ok, "TYP", "family \(typ.familyID), \(Fmt.bytes(Int64(typ.size)))")
        guard let families = ImgFamilies.of(url, files: files) else {
            if isNumbered(in: files, by: typ.familyID) { return fits }
            return MapFinding(.warn, "TYP", "family \(typ.familyID), and no list of tiles to compare it with")
        }
        guard families.contains(typ.familyID) else {
            let others = families.sorted().map(String.init).joined(separator: ", ")
            return MapFinding(
                .fail,
                "TYP",
                "family \(typ.familyID), the tiles have family \(others) — the device does not apply the TYP"
            )
        }
        return fits
    }

    /// As kmap numbers the tiles: the family, then 4 digits.
    private static func isNumbered(in files: [ImgSubFile], by family: Int) -> Bool {
        files.contains { $0.ext.uppercased() == "TRE" && Int($0.name).map { $0 / 10_000 } == family }
    }
}
