import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Kinds of network errors by the use of another try.
enum NetworkFault {
    /// Errors of the address, the certificate or this computer, the same at every try.
    private static let lasting: Set<URLError.Code> = [
        .cancelled, .badURL, .unsupportedURL, .userCancelledAuthentication, .userAuthenticationRequired,
        .appTransportSecurityRequiresSecureConnection, .fileDoesNotExist, .fileIsDirectory,
        .noPermissionsToReadFile, .dataLengthExceedsMaximum, .serverCertificateHasBadDate,
        .serverCertificateUntrusted, .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
        .clientCertificateRejected, .clientCertificateRequired, .cannotCreateFile, .cannotOpenFile,
        .cannotCloseFile, .cannotWriteToFile, .cannotRemoveFile, .cannotMoveFile
    ]

    private static let nowhere: Set<URLError.Code> = [
        .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .timedOut
    ]

    /// A passing status, or any error of the network except the lasting ones. Also a redirect loop,
    /// as 1 proxy of a mirror may loop and the next serve the file.
    static func isPassing(_ error: Error) -> Bool {
        if case DownloadError.badStatus(let code, _) = error { return DownloadError.isPassing(status: code) }
        return isOfNetwork(error) && !isOfNetwork(error, oneOf: lasting)
    }

    /// Whether the address refuses, is silent, cannot be reached, or fails the same way at each
    /// try.
    static func isOfAddress(_ error: Error) -> Bool {
        if case DownloadError.badStatus = error { return true }
        return isOfNetwork(error, oneOf: nowhere.union(lasting))
    }

    /// By domain and code: on Linux the error is an NSError that may not cast to URLError.
    static func isOfNetwork(_ error: Error, oneOf codes: Set<URLError.Code>? = nil) -> Bool {
        let found = error as NSError
        guard found.domain == NSURLErrorDomain else { return false }
        return codes?.contains { $0.rawValue == found.code } ?? true
    }
}
