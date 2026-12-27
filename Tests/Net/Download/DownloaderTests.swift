import XCTest

@testable import kmap

/// A download without a server.
final class DownloaderTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The second run waits, as both would write into the same parts.
    func testADownloadAnotherRunHoldsIsWaitedForUntilCancelled() throws {
        let destination = directory.appendingPathComponent("held.osm.pbf")
        Paths.ensure(Paths.locks)
        let held = HeldLock(trying: DownloadLock.file(for: destination))
        XCTAssertNotNil(held)
        let downloader = Downloader(log: Log())
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { downloader.cancel() }
        let outcome = try blocking { () async -> String in
            do {
                _ = try await downloader.download(
                    url: URL(string: "https://example.invalid/x")!,
                    to: destination,
                    connections: 2
                )
                return "downloaded"
            } catch DownloadError.cancelled {
                return "cancelled"
            } catch {
                return "\(error)"
            }
        }
        XCTAssertEqual(outcome, "cancelled")
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path + ".part0"), "nothing was written")
        withExtendedLifetime(held) {}
    }

    func testADownloaderIsCancelledThroughItsSession() {
        let downloader = Downloader(log: Log())
        XCTAssertFalse(downloader.wasCancelled)
        downloader.cancel()
        XCTAssertTrue(downloader.wasCancelled)
    }
}
