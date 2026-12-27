import Foundation

/// `shop=no` is no shop, though `shop=*` would draw one, as a point and as an area.
struct AbsentKindPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: kinds that a place is not"
        let rules = ["amenity", "healthcare", "man_made", "office", "shop", "tourism"]
            .map { "\($0)=no { delete \($0) }" }
        let block = ([marker + " ----------------------------------------"] + rules).joined(separator: "\n")
        var patched = false
        for file in ["points", "polygons"] where try files.prepend(block, marked: marker, to: file) { patched = true }
        if patched { log.append("tags with the value `no` removed") }
    }
}
