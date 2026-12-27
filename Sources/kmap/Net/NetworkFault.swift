import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Kinds of errors by what another try may bring.
enum NetworkFault {
    /// Errors of the address, of the certificate or of this computer. Another try has the same.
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

    /// A passing status, or any error of the network but the lasting ones. So a redirect loop: of
    /// the proxies of a mirror, 1 may loop and the next serve the file.
    static func isPassing(_ error: Error) -> Bool {
        if case DownloadError.badStatus(let code) = error { return DownloadError.isPassing(status: code) }
        return isOfNetwork(error) && !isOfNetwork(error, oneOf: lasting)
    }

    /// Whether the address refuses, is silent, cannot be reached, or has the same for each try.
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
