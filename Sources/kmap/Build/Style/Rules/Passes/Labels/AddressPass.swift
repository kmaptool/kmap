import Foundation

struct AddressPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: generic address fallback"
        let rules = """
            \(marker) ------------------------------------
            # For countries mkgmap has no rules for. The admin_level tags come with --bounds. 8 is a
            # municipality nearly everywhere, 9 and 10 its parts, 7 and 6 what it is part of.

            mkgmap:city!=* & mkgmap:admin_level8=* { set mkgmap:city='${mkgmap:admin_level8}' }
            mkgmap:city!=* & mkgmap:admin_level9=* { set mkgmap:city='${mkgmap:admin_level9}' }
            mkgmap:city!=* & mkgmap:admin_level10=* { set mkgmap:city='${mkgmap:admin_level10}' }
            mkgmap:city!=* & mkgmap:admin_level7=* { set mkgmap:city='${mkgmap:admin_level7}' }
            mkgmap:city!=* & mkgmap:admin_level6=* { set mkgmap:city='${mkgmap:admin_level6}' }

            mkgmap:region!=* & mkgmap:admin_level4=* { set mkgmap:region='${mkgmap:admin_level4}' }
            mkgmap:region!=* & mkgmap:admin_level5=* { set mkgmap:region='${mkgmap:admin_level5}' }
            """

        var patched = 0
        // At the end, so in `<finalize>`: an address known by then stays.
        for file in RuleFiles.drawing where try files.append(rules, marked: marker, to: file) { patched += 1 }
        guard patched > 0 else { return }
        log.append("generic address fallback added (\(patched) rule file(s))")
    }
}
