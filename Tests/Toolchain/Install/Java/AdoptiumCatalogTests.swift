import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class AdoptiumCatalogTests: XCTestCase {
    func testEachPlatformAsksForItsOwnBuild() {
        XCTAssertEqual(AdoptiumCatalog.operatingSystem(.macOS), "mac")
        XCTAssertEqual(AdoptiumCatalog.operatingSystem(.linux), "linux")
        XCTAssertEqual(AdoptiumCatalog.operatingSystem(.windows), "windows")
        XCTAssertEqual(AdoptiumCatalog.operatingSystem(.wsl), "linux")
    }

    func testTheAddressNamesThePlatformTheProcessorAndTheImage() throws {
        let url = try XCTUnwrap(AdoptiumCatalog.address(of: 21, on: .windows, architecture: "x64"))
        XCTAssertTrue(
            url.absoluteString.hasPrefix(
                "https://api.adoptium.net/v3/assets/latest/21/hotspot?"
            ),
            url.absoluteString
        )
        let query = try XCTUnwrap(
            URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems
        )
        let asked = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(asked["os"], "windows")
        XCTAssertEqual(asked["architecture"], "x64")
        // A JDK: the patch is compiled.
        XCTAssertEqual(asked["image_type"], "jdk")
        XCTAssertEqual(asked["vendor"], "eclipse")
    }

    func testAProcessorWithNoPublishedBuildIsNotOfferedOne() {
        XCTAssertFalse(AdoptiumCatalog.isAvailable(architecture: "unknown"))
        XCTAssertTrue(AdoptiumCatalog.isAvailable(architecture: "x64"))
    }

    private func asset(
        name: String,
        link: String,
        checksum: String?,
        size: Int = 100,
        release: String = "jdk-21.0.1+12"
    ) -> [String: Any] {
        var package: [String: Any] = ["name": name, "link": link, "size": size]
        if let checksum { package["checksum"] = checksum }
        return ["release_name": release, "binary": ["package": package]]
    }

    private func data(_ objects: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: objects)
    }

    func testTheReleaseIsReadOutOfWhatTheApiAnswered() throws {
        let answer = try data([
            asset(
                name: "OpenJDK21U-jdk_aarch64_mac_hotspot_21.0.1_12.tar.gz",
                link: "https://example.invalid/jdk.tar.gz",
                checksum: "ABCD1234",
                size: 200_073_404
            )
        ])
        let release = try AdoptiumCatalog.release(in: answer, of: 25)
        XCTAssertEqual(release.name, "jdk-21.0.1+12")
        XCTAssertEqual(release.fileName, "OpenJDK21U-jdk_aarch64_mac_hotspot_21.0.1_12.tar.gz")
        XCTAssertEqual(release.link.absoluteString, "https://example.invalid/jdk.tar.gz")
        XCTAssertEqual(release.checksum, "abcd1234")
        XCTAssertEqual(release.bytes, 200_073_404)
    }

    func testABuildPublishedWithNoChecksumIsPassedOver() throws {
        let answer = try data([
            asset(name: "unchecked.tar.gz", link: "https://example.invalid/a", checksum: nil),
            asset(name: "checked.tar.gz", link: "https://example.invalid/b", checksum: "ff")
        ])
        XCTAssertEqual(try AdoptiumCatalog.release(in: answer, of: 25).fileName, "checked.tar.gz")
    }

    func testAnEmptyListingIsAnError() throws {
        XCTAssertThrowsError(try AdoptiumCatalog.release(in: try data([]), of: 25)) { error in
            XCTAssertEqual(error as? JavaInstallError, .noRelease(AdoptiumCatalog.features[0]))
        }
    }

    func testNonsenseFromTheApiIsAnErrorRatherThanACrash() {
        XCTAssertThrowsError(try AdoptiumCatalog.release(in: Data("not json".utf8), of: 25)) { error in
            XCTAssertEqual(error as? JavaInstallError, .unreadableListing)
            XCTAssertFalse(JavaInstallError.allowsOlder(error, than: 25))
        }
        XCTAssertThrowsError(try AdoptiumCatalog.release(in: Data(#"{"error": "no"}"#.utf8), of: 25)) {
            XCTAssertEqual($0 as? JavaInstallError, .noRelease(25))
        }
    }

    func testTheNewestLongTermJavaIsAskedFirstAndAnOlderOneKept() {
        XCTAssertEqual(AdoptiumCatalog.features, [25, 21])
        XCTAssertGreaterThanOrEqual(
            AdoptiumCatalog.features[0],
            JavaWarmStart.leastMajor,
            "the first choice starts mkgmap warm"
        )
        let first = AdoptiumCatalog.address(of: 25, on: .linux, architecture: "x64")?.absoluteString ?? ""
        XCTAssertTrue(first.contains("/latest/25/"), first)
        let older = AdoptiumCatalog.address(of: 21, on: .linux, architecture: "x64")?.absoluteString ?? ""
        XCTAssertTrue(older.contains("/latest/21/"), older)
    }

    #if !os(Windows)
    func testAServerThatFailsOnceIsAskedAgain() async throws {
        let asked = Counter()
        let server = try LoopbackServer { request in
            asked.increment()
            return asked.value == 1 ? .init(status: 503) : .serving(Data("[]".utf8), to: request)
        }
        addTeardownBlock { server.stop() }
        do {
            _ = try await AdoptiumCatalog.latest(25, at: server.url("/x"))
            XCTFail("the listing is empty")
        } catch { XCTAssertEqual(error as? JavaInstallError, .noRelease(25)) }
        XCTAssertEqual(asked.value, 2)
    }

    func testAJavaThatTheServerDoesNotHaveIsNoRelease() async throws {
        let server = try LoopbackServer { _ in .init(status: 404) }
        addTeardownBlock { server.stop() }
        do {
            _ = try await AdoptiumCatalog.latest(25, at: server.url("/x"))
            XCTFail("there is none")
        } catch { XCTAssertEqual(error as? JavaInstallError, .noRelease(25)) }
    }
    #endif
}
