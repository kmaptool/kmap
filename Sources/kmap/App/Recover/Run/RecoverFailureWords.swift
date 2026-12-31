import Foundation

enum RecoverFailureWords {
    /// A URL error names the session, not the remedy.
    static func of(_ error: Error) -> String {
        let code = (error as NSError).domain == NSURLErrorDomain ? (error as NSError).code : nil
        switch code {
        case NSURLErrorTimedOut:
            return t("the download server did not answer in time — try again, or later if it is busy")
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
            NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
            return t("no connection to the download server — check the network and try again")
        case .some:
            return t("the download did not go through: %@", error.localizedDescription)
        case nil:
            return trouble(error) ?? ErrorWords.of(error)
        }
    }

    /// The text of the CLI names a flag to pass.
    private static func trouble(_ error: Error) -> String? {
        guard let trouble = error as? RecoveryTrouble else { return nil }
        switch trouble {
        case .noTiles: return t("the file holds no map tiles — is it a Garmin .img?")
        case .noElements: return t("no map objects within the downloaded regions: the map file may be damaged")
        case .noSuchMap(let url): return t("no such map: %@", PathText.display(url))
        case .noSuchExtract(let url): return t("no such extract: %@", PathText.display(url))
        case .unreadableExtract(let url, let why): return t("%@ cannot be read: %@", url.lastPathComponent, "\(why)")
        case .noExtracts, .extractMissesMap, .tooLittleGround: return nil
        }
    }
}
