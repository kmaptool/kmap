import XCTest

@testable import kmap

/// A folder with a jar and a cache folder of its own.
class WarmStartTestCase: XCTestCase {
    var folder: URL!

    var jar: URL { folder.appendingPathComponent("mkgmap-patched.jar") }
    var caches: URL { folder.appendingPathComponent("warm-start", isDirectory: true) }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("warm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTools.write(Data("jar".utf8), to: jar)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Skipped where links are refused.
    func makeLink(_ link: URL, to target: URL) throws {
        do {
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        } catch {
            throw XCTSkip("this machine does not let a test make links: \(error)")
        }
    }

    func java(_ version: String) -> JavaRuntime {
        JavaRuntime(path: "/usr/bin/java", version: version, options: [])
    }
}
