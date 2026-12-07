import XCTest

@testable import kmap

final class BuildManifestTests: XCTestCase {
    func testTheFilesAndTheChoicesAreNamed() {
        let text = manifest(.img)
        XCTAssertTrue(text.contains("region        Small Region  [continent/small-region]\n"), text)
        XCTAssertTrue(text.contains("              kmap.img  \(Fmt.bytes(5_000_000))\n"), text)
        XCTAssertTrue(text.contains("contours      off\n"), text)
        XCTAssertTrue(text.contains("elevation     —\n"), text)
    }

    func testOnlyWhatWasWrittenIsExplained() {
        XCTAssertTrue(manifest(.img).contains(".img files"))
        XCTAssertFalse(manifest(.img).contains(".gmap folder"))
        XCTAssertTrue(manifest(.gmap).contains(".gmap folder"))
        XCTAssertFalse(manifest(.gmap).contains(".img files"))
    }

    private func manifest(_ format: OutputFormat) -> String {
        let recipe = PipelineFixture.recipe {
            $0.format = format
            $0.contours = false
            $0.demLayer = false
        }
        let output = BuildOutput(name: "kmap.img", url: URL(fileURLWithPath: "/out/kmap.img"), size: 5_000_000)
        return BuildManifest(recipe: recipe, outputs: [output]).text
    }
}
