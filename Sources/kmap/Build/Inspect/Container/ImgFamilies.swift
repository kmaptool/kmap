import Foundation

/// The families of the maps in an `.img`, from its MPS file. A record is its type in 1 byte, its
/// length in 2, and the content. That of a map, `L`, or a family, `F`, begins with the product id
/// and the family id, 2 bytes each.
enum ImgFamilies {
    /// The list of a country has some 100 kB.
    private static let mostBytes = 16 << 20
    private static let recordHead = 3, identityBytes = 4

    /// Nil where the file has no list.
    static func of(_ url: URL, files: [ImgSubFile]) -> Set<Int>? {
        guard let list = files.first(where: { $0.ext.uppercased() == "MPS" }),
            list.size <= mostBytes, let data = ImgContainer.read(list, from: url)
        else { return nil }
        let families = families(in: [UInt8](data))
        return families.isEmpty ? nil : families
    }

    static func families(in list: [UInt8]) -> Set<Int> {
        var families: Set<Int> = [], at = 0
        while at + recordHead <= list.count {
            let kind = list[at], length = number(list, at + 1), content = at + recordHead
            if [UInt8(ascii: "L"), UInt8(ascii: "F")].contains(kind), length >= identityBytes,
                content + identityBytes <= list.count
            {
                families.insert(number(list, content + 2))
            }
            at = content + length
        }
        return families
    }

    private static func number(_ bytes: [UInt8], _ at: Int) -> Int { Int(bytes[at]) | Int(bytes[at + 1]) << 8 }
}
