import Foundation

/// Errors in words for a person. A system error printed as it is has its whole record, with a
/// memory address.
enum ErrorWords {
    /// The domains of the errors Foundation and the system raise.
    private static let systemDomains: Set<String> = [
        NSCocoaErrorDomain, NSPOSIXErrorDomain, "NSURLErrorDomain", "NSOSStatusErrorDomain"
    ]

    /// Codes of Cocoa for an unknown cause.
    private static let unknownCauses: Set<Int> = [
        CocoaError.fileReadUnknown.rawValue, CocoaError.fileWriteUnknown.rawValue
    ]

    static func of(_ error: Error) -> String {
        if let words = (error as? LocalizedError)?.errorDescription { return words }
        // Their own description has the key and the path that failed, which the localized words of
        // a Mac lack.
        if error is DecodingError || error is EncodingError { return "\(error)" }
        // System errors have words of their own in any form: CocoaError, URLError, POSIXError or
        // NSError. A type of kmap prints as its case.
        let ns = error as NSError
        guard type(of: error) is NSError.Type || systemDomains.contains(ns.domain) else { return "\(error)" }
        // An unknown cause may be known to the error below, as "File too large" is.
        if ns.domain == NSCocoaErrorDomain, unknownCauses.contains(ns.code),
            let cause = ns.userInfo[NSUnderlyingErrorKey] as? Error
        {
            return naming(ns, in: of(cause))
        }
        return naming(ns, in: error.localizedDescription)
    }

    /// Adds the file or address of an error where its words lack it.
    private static func naming(_ ns: NSError, in words: String) -> String {
        // The file or address, which Linux and Windows leave out of the words, and every system for
        // an address. A file by its path.
        func named(_ url: URL?) -> String? { url.map { $0.isFileURL ? $0.path : $0.absoluteString } }
        let subject =
            ns.userInfo[NSFilePathErrorKey] as? String
            ?? named(ns.userInfo[NSURLErrorKey] as? URL)
            ?? ns.userInfo["NSErrorFailingURLStringKey"] as? String
            ?? named(ns.userInfo["NSErrorFailingURLKey"] as? URL)
        guard let subject, !subject.isEmpty, !words.contains(subject) else { return words }
        return "\(words) (\(subject))"
    }
}
