import Foundation

enum StyleIDs {
    /// - Parameter owners: whose each id was before, which it stays.
    static func distinct(_ styles: [MapStyle], owners: [String: String] = [:]) -> [MapStyle] {
        zip(styles, assigned(to: styles, owners: owners)).map { $0.id == $1 ? $0 : renamed($0, to: $1) }
    }

    /// An id that is free goes to the first style of that name, and the others are numbered. An
    /// id another style has for its name is never given away.
    private static func assigned(to styles: [MapStyle], owners: [String: String]) -> [String] {
        let names = Set(styles.map(\.id))
        var ids: [String?] = styles.map { _ in nil }
        var taken: Set<String> = []
        func give(_ id: String, to index: Int) {
            ids[index] = id
            taken.insert(id)
        }
        for (index, style) in styles.enumerated() {
            let key = StyleIDOwners.key(of: style)
            let recorded = owners.filter { id, owner in
                owner == key && !taken.contains(id)
                    && (id == style.id || (isNumbered(id, of: style.id) && !names.contains(id)))
            }.keys
            if let id = recorded.min() { give(id, to: index) }
        }
        for (index, style) in styles.enumerated() where ids[index] == nil && !taken.contains(style.id) {
            give(style.id, to: index)
        }
        for (index, style) in styles.enumerated() where ids[index] == nil {
            var number = 2
            while taken.contains("\(style.id)-\(number)") || names.contains("\(style.id)-\(number)") { number += 1 }
            give("\(style.id)-\(number)", to: index)
        }
        return zip(styles, ids).map { $1 ?? $0.id }
    }

    private static func isNumbered(_ id: String, of name: String) -> Bool {
        guard id.hasPrefix(name + "-") else { return false }
        let number = id.dropFirst(name.count + 1)
        return !number.isEmpty && number.allSatisfy(\.isNumber)
    }

    /// The rules kmap makes for a library style go to a folder with the same number.
    private static func renamed(_ style: MapStyle, to id: String) -> MapStyle {
        var folder = style.styleDirectory
        if case .importedTYP = style.origin, let own = folder, StyleFolders.isRecovered(own) {
            let name = own.lastPathComponent + id.dropFirst(style.id.count)
            folder = own.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        }
        return MapStyle(
            id: id,
            name: style.name,
            summary: style.summary,
            origin: style.origin,
            styleDirectory: folder,
            typURL: style.typURL,
            familyID: style.familyID,
            productID: style.productID
        )
    }
}
