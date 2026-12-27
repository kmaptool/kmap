/// The address and the phone of a venue. A receiver shows them of a place, and finds it by them.
struct VenueContact: Equatable {
    /// What a house number counts in. The first one counts.
    private static let roadKeys = ["addr:street", "addr:place"]
    /// Those that mkgmap reads.
    private static let addressKeys = roadKeys + ["addr:city", "addr:postcode", "addr:housename", houseNumberKey]
    private static let houseNumberKey = "addr:housenumber"
    /// The first one counts.
    private static let phoneKeys = ["phone", "contact:phone"]

    private static let keys = Set(addressKeys + phoneKeys)

    /// By the key.
    private var address: [String: String]
    /// Empty where there is none.
    private var phone: String

    init(_ tags: [(String, String)] = []) {
        let values = Dictionary(tags) { _, last in last }
        address = values.filter { Self.addressKeys.contains($0.key) }
        phone = Self.phoneKeys.lazy.compactMap { values[$0] }.first ?? ""
    }

    /// The tags of an object.
    init(_ block: OSMBlock, count: Int, _ pair: (Int) -> (key: Int32, value: Int32)) {
        self.init(
            (0..<count).compactMap { at in
                let (key, value) = pair(at), word = block.text(Int(key))
                return Self.keys.contains(word) ? (word, block.text(Int(value))) : nil
            }
        )
    }

    private init(address: [String: String], phone: String) {
        self.address = address
        self.phone = phone
    }

    var isEmpty: Bool { address.isEmpty && phone.isEmpty }
    var hasHouseNumber: Bool { address[Self.houseNumberKey] != nil }
    var withoutPhone: VenueContact { VenueContact(address: address, phone: "") }

    /// In the order of the keys.
    var tags: [(String, String)] {
        address.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
            + (phone.isEmpty ? [] : [(Self.phoneKeys[0], phone)])
    }

    /// What this one lacks of others of the same place. Of 2 addresses no third is made, and of
    /// addresses or phones that differ none is taken.
    func lacking(of others: [VenueContact]) -> VenueContact {
        let phones = Set(others.map(\.phone).filter { !$0.isEmpty })
        return VenueContact(
            address: missing(of: others.map(\.address)),
            phone: phone.isEmpty && phones.count == 1 ? phones.first ?? "" : ""
        )
    }

    private func missing(of others: [[String: String]]) -> [String: String] {
        var whole: [String: String] = [:]
        for other in others where Self.agree(address, other) {
            guard Self.agree(whole, other) else { return [:] }
            whole.merge(other) { own, _ in own }
        }
        return whole.filter { address[$0.key] == nil }
    }

    private static func agree(_ one: [String: String], _ other: [String: String]) -> Bool {
        guard one.allSatisfy({ other[$0.key] ?? $0.value == $0.value }) else { return false }
        let roads = [one, other].compactMap { address in roadKeys.first { address[$0] != nil } }
        return Set(roads).count < 2
    }
}
