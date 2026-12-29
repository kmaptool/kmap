import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The JDK builds of Eclipse Temurin.
enum AdoptiumCatalog {
    /// Long-term releases, newest first. From 25 on mkgmap has a warm start, see `JavaWarmStart`.
    static let features = [25, 21]

    /// Of this build of kmap: x64 under Rosetta, as for the JDK that runs there.
    static var architecture: String {
        #if arch(arm64)
        return "aarch64"
        #elseif arch(x86_64)
        return "x64"
        #elseif arch(arm)
        return "arm"
        #else
        return "unknown"
        #endif
    }

    static func isAvailable(architecture: String = Self.architecture) -> Bool { architecture != "unknown" }

    static func operatingSystem(_ platform: Platform) -> String {
        switch platform {
        case .macOS: return "mac"
        case .linux, .wsl: return "linux"
        case .windows: return "windows"
        }
    }

    static func address(
        of feature: Int,
        on platform: Platform = Platform.current,
        architecture: String = Self.architecture
    ) -> URL? {
        var components = URLComponents(string: "https://api.adoptium.net/v3/assets/latest/\(feature)/hotspot")
        components?.queryItems = [
            URLQueryItem(name: "architecture", value: architecture),
            URLQueryItem(name: "image_type", value: "jdk"),
            URLQueryItem(name: "os", value: operatingSystem(platform)),
            URLQueryItem(name: "vendor", value: "eclipse")
        ]
        return components?.url
    }

    static func latest(_ feature: Int) async throws -> JavaRelease {
        guard let address = address(of: feature) else { throw JavaInstallError.unsupportedMachine }
        return try await latest(feature, at: address)
    }

    static func latest(_ feature: Int, at address: URL) async throws -> JavaRelease {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData)
        // The API refuses a request without it.
        request.setValue("kmap/\(Version.number)", forHTTPHeaderField: "User-Agent")
        do {
            return try release(in: try await Retry.repeating { try await Fetch.data(request) }, of: feature)
        } catch DownloadError.badStatus(404, _) {
            throw JavaInstallError.noRelease(feature)
        }
    }

    /// The newest with a checksum.
    static func release(in listing: Data, of feature: Int) throws -> JavaRelease {
        guard let parsed = try? JSONSerialization.jsonObject(with: listing) else {
            throw JavaInstallError.unreadableListing
        }
        // An object instead of a list is an error message.
        for entry in parsed as? [[String: Any]] ?? [] {
            guard let binary = entry["binary"] as? [String: Any],
                let package = binary["package"] as? [String: Any],
                let name = package["name"] as? String,
                let link = (package["link"] as? String).flatMap(URL.init(string:)),
                let checksum = package["checksum"] as? String, !checksum.isEmpty
            else { continue }
            return JavaRelease(
                name: entry["release_name"] as? String ?? name,
                fileName: name,
                link: link,
                checksum: checksum.lowercased(),
                bytes: package["size"] as? Int ?? 0
            )
        }
        throw JavaInstallError.noRelease(feature)
    }
}
