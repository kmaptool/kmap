import Foundation

/// The TYPs in the library, by bytes and by product.
struct HeldTyps {
    /// Fingerprint to the name in the library. An entry imported as source is only in `families`.
    private(set) var exact: [UInt64: String] = [:]
    /// `family-product`.
    private(set) var families: Set<String> = []

    init() {}

    init(in library: URL) {
        let entries = TypLibrary.contents(in: library)
        let names = Set(entries.map(Self.name))
        // An original may be left without its entry in a folder tidied by hand.
        for original in TypLibrary.contents(in: TypKeptFiles.originalsDirectory(in: library))
        where names.contains(Self.name(of: original)) {
            add(original)
        }
        for entry in entries {
            guard let info = TypInfo.read(entry) else { continue }
            families.insert("\(info.familyID)-\(info.productID)")
            if entry.pathExtension.lowercased() == "typ" { add(entry) }
        }
    }

    func holding(of candidate: TypCandidate) -> TypHolding {
        if candidate.fingerprint != 0, let name = exact[candidate.fingerprint] { return .exact(name) }
        return families.contains("\(candidate.familyID)-\(candidate.productID)") ? .family : .none
    }

    private static func name(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    private mutating func add(_ typ: URL) {
        let mark = TypFingerprint.of(typ)
        if mark != 0 { exact[mark] = Self.name(of: typ) }
    }
}
