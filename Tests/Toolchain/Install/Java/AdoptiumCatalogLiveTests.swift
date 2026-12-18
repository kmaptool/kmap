import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Skipped unless `KMAP_NET_TESTS` is set.
final class AdoptiumCatalogLiveTests: XCTestCase {
    func testTheApiStillAnswersInTheShapeTheParserReads() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["KMAP_NET_TESTS"] != nil,
            "set KMAP_NET_TESTS to ask Adoptium"
        )
        for platform: Platform in [.macOS, .linux, .windows] {
            for architecture in ["x64", "aarch64"] {
                let url = try XCTUnwrap(
                    AdoptiumCatalog.address(of: 25, on: platform, architecture: architecture)
                )
                var request = URLRequest(url: url)
                request.setValue("kmap/\(Version.number)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                XCTAssertEqual(
                    (response as? HTTPURLResponse)?.statusCode,
                    200,
                    "\(platform) \(architecture)"
                )
                let release = try AdoptiumCatalog.release(in: data, of: 25)
                XCTAssertEqual(release.checksum.count, 64, "a SHA-256 in hex")
                XCTAssertGreaterThan(release.bytes, 50_000_000, "a JDK is not small")
                XCTAssertTrue(
                    release.link.absoluteString.hasPrefix("https://"),
                    release.link.absoluteString
                )
                XCTAssertEqual(
                    release.fileName.hasSuffix(".zip"),
                    platform == .windows,
                    release.fileName
                )
            }
        }
    }
}
