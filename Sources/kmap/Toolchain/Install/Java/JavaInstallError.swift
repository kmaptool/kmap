import Foundation

enum JavaInstallError: Error, Equatable, LocalizedError {
    case unsupportedMachine
    case noRelease(Int)
    /// As the page of a proxy.
    case unreadableListing
    case badChecksum(expected: String, got: String)
    case doesNotRun

    var errorDescription: String? {
        switch self {
        case .unsupportedMachine: return t("no Java build is published for this kind of machine")
        case .noRelease(let feature): return t("Adoptium listed no Java %d build for this machine", feature)
        case .unreadableListing:
            return t("the answer to the Java lookup is not Adoptium's list — a proxy or a network page in the way?")
        case .badChecksum(let expected, let got):
            return t("the download does not match its published checksum (expected %1$@, got %2$@)", expected, got)
        case .doesNotRun: return t("the java in the downloaded archive does not run on this machine")
        }
    }

    /// A failure of the network or the disk would meet an older Java too.
    static func allowsOlder(_ error: Error, than feature: Int) -> Bool {
        guard let error = error as? JavaInstallError else { return false }
        return [.noRelease(feature), .unsupportedMachine, .doesNotRun].contains(error)
    }
}
