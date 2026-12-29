import Foundation

/// The fields and the values of a settings file unknown to this version, as those of a newer one.
struct UnknownFields {
    private typealias Object = [String: Any]

    private var found = false

    /// `new` with what is unknown in `file`. Nil where nothing is. A value that was not read is kept
    /// until it is changed.
    /// - Parameter read: the part of the file that this version read. A field of it that `new`
    ///   lacks was removed.
    static func carried(from file: Data, read: Data, into new: Data) -> Data? {
        guard let file = object(file), let read = object(read), let new = object(new) else { return nil }
        var unknown = UnknownFields()
        let whole = unknown.merged(file, read, new)
        return unknown.found
            ? try? JSONSerialization.data(withJSONObject: whole, options: [.prettyPrinted, .sortedKeys]) : nil
    }

    private mutating func merged(_ file: Object, _ read: Object, _ new: Object) -> Object {
        var out = new
        for (key, value) in file {
            if let now = new[key], let before = read[key] {
                out[key] = merged(value, before, now)
            } else if read[key] == nil, new[key] == nil {
                out[key] = value
                found = true
            }
        }
        return out
    }

    /// The entries of a list are the same by their `id`.
    private mutating func merged(_ file: Any, _ read: Any, _ new: Any) -> Any {
        if let file = file as? Object, let read = read as? Object, let new = new as? Object {
            return merged(file, read, new)
        }
        guard let file = Self.byID(file), let read = Self.byID(read), let new = new as? [Object] else {
            guard Self.isSame(read, new), !Self.isSame(file, read) else { return new }
            found = true
            return file
        }
        return new.map { entry -> Object in
            guard let id = entry["id"] as? String, let old = file[id], let before = read[id] else { return entry }
            return merged(old, before, entry)
        }
    }

    private static func byID(_ list: Any) -> [String: Object]? {
        (list as? [Object]).map { list in
            Dictionary(list.compactMap { entry in (entry["id"] as? String).map { ($0, entry) } }) { first, _ in first }
        }
    }

    private static func isSame(_ one: Any, _ other: Any) -> Bool {
        func text(_ value: Any) -> Data? { try? JSONSerialization.data(withJSONObject: [value], options: .sortedKeys) }
        return text(one) == text(other)
    }

    private static func object(_ data: Data) -> Object? {
        (try? JSONSerialization.jsonObject(with: data)) as? Object
    }
}
