import Foundation

/// Strings are made on first use. For 1 thread.
final class StringPool {
    private let raw: [UnsafeRawBufferPointer]
    /// An array would be checked for overlapping access at every use.
    private let made: UnsafeMutablePointer<String?>

    init(_ raw: [UnsafeRawBufferPointer]) {
        self.raw = raw
        made = .allocate(capacity: raw.count)
        made.initialize(repeating: nil, count: raw.count)
    }

    deinit {
        made.deinitialize(count: raw.count).deallocate()
    }

    var count: Int { raw.count }

    /// Empty for an index outside the table.
    func text(_ index: Int) -> String {
        guard raw.indices.contains(index) else { return "" }
        if let known = made[index] { return known }
        let word = String(decoding: raw[index], as: UTF8.self)
        made[index] = word
        return word
    }

    func all() -> [String] {
        raw.indices.map { text($0) }
    }

    func bytes(_ index: Int) -> UnsafeRawBufferPointer? {
        raw.indices.contains(index) ? raw[index] : nil
    }
}
