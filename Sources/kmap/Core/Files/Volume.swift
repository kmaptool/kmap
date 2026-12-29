import Foundation

enum Volume {
    /// Nil where unknown.
    static func id(of url: URL) -> String? {
        #if canImport(Darwin)
        ((try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject)?.description
        #elseif os(Windows)
        Win32Path.volume(of: url.nativePath)
        #else
        device(of: url).map { "\($0)" }
        #endif
    }

    /// Whether 2 existing paths are on 1 volume. False where unknown.
    static func same(_ a: URL, _ b: URL) -> Bool {
        #if os(Windows)
        guard let one = id(of: a), let other = id(of: b) else { return false }
        #else
        guard let one = device(of: a), let other = device(of: b) else { return false }
        #endif
        return one == other
    }

    /// Whether names that differ only in case are 1 file.
    static func foldsCase(in folder: URL) -> Bool {
        #if os(Windows)
        return true
        #elseif canImport(Darwin)
        let values = try? folder.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
        return values?.volumeSupportsCaseSensitiveNames == false
        #else
        return false
        #endif
    }

    /// In bytes, nil where unknown. On Darwin with the purgeable space, which is 0 on some volumes.
    static func freeSpace(at url: URL) -> Int64? {
        #if canImport(Darwin)
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
            let capacity = values.volumeAvailableCapacityForImportantUsage, capacity > 0
        {
            return capacity
        }
        #endif
        return (try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity
            .map(Int64.init)
    }

    #if !os(Windows)
    private static func device(of url: URL) -> dev_t? {
        var held = stat()
        return stat(url.path, &held) == 0 ? held.st_dev : nil
    }
    #endif
}
