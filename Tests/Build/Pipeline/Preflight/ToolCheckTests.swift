import XCTest

@testable import kmap

final class ToolCheckTests: XCTestCase {
    /// Other tests put a real mkgmap into the test root, so it is set aside.
    func testAMissingToolStopsTheBuild() async throws {
        let mkgmap = Paths.tools.appendingPathComponent("mkgmap", isDirectory: true)
        if FileTools.exists(mkgmap) {
            let aside = Paths.tools.appendingPathComponent("mkgmap-aside-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.moveItem(at: mkgmap, to: aside)
            addTeardownBlock { try? FileManager.default.moveItem(at: aside, to: mkgmap) }
        }
        let build = PipelineFixture.context()
        guard build.toolchain.findMkgmap() == nil else {
            throw XCTSkip("this machine has an mkgmap outside the test root")
        }
        do {
            try await ToolCheck(context: build).run()
            XCTFail("no tool was missing")
        } catch BuildError.missingTool {
        } catch {
            XCTFail("\(error)")
        }
    }
}
