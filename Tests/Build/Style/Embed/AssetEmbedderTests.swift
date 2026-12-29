import XCTest

@testable import kmap

final class AssetEmbedderTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-embed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for asset in EmbeddedAssets.all {
            let url = directory.appendingPathComponent(asset.path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try FileTools.write("payload of \(asset.property)\nsecond line\n", to: url)
        }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testEveryAssetBecomesAProperty() throws {
        let made = try AssetEmbedder.render(from: directory)
        for asset in EmbeddedAssets.all {
            XCTAssertTrue(made.contains("static let \(asset.property) ="), asset.property)
            XCTAssertTrue(made.contains("payload of \(asset.property)"), asset.property)
        }
        XCTAssertTrue(made.contains("static let styleInfo ="))
        // The formatter skips the generated file.
        XCTAssertTrue(made.hasPrefix("// swift-format-ignore-file\nimport Foundation\n"))
        XCTAssertTrue(made.hasSuffix("}\n"))
    }

    /// The trailing newline of the text is part of the literal, so the closing delimiter is on the
    /// next line.
    func testAPayloadKeepsItsTrailingNewline() throws {
        let made = try AssetEmbedder.render(from: directory)
        XCTAssertTrue(made.contains("second line\n\n\"\"\"#####"))
    }

    func testAMissingAssetIsNamed() throws {
        try FileManager.default.removeItem(
            at: directory.appendingPathComponent(EmbeddedAssets.all[0].path)
        )
        XCTAssertThrowsError(try AssetEmbedder.render(from: directory)) { error in
            XCTAssertTrue("\(error)".contains("missing asset"))
        }
    }

    /// A closing delimiter in the text would end the literal, and the rest would be compiled as
    /// Swift.
    func testAPayloadThatCouldCloseItsOwnLiteralIsRefused() throws {
        let url = directory.appendingPathComponent(EmbeddedAssets.all[0].path)
        try FileTools.write("before\n\"\"\"#####\nafter\n", to: url)
        XCTAssertThrowsError(try AssetEmbedder.render(from: directory)) { error in
            XCTAssertTrue("\(error)".contains("cannot be embedded"))
        }
    }

    /// The committed source must equal the rendered Assets/.
    func testTheCommittedSourceMatchesTheAssetsItWasMadeFrom() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Embed
            .deletingLastPathComponent()  // Style
            .deletingLastPathComponent()  // Build
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // repository
        let assets = root.appendingPathComponent("Assets")
        try XCTSkipUnless(FileTools.exists(assets), "not a working copy")
        let generated = try AssetEmbedder.render(from: assets)
        let committed = try String(
            contentsOf: root.appendingPathComponent("Sources/kmap/Build/Style/StyleAssets.swift"),
            encoding: .utf8
        )
        XCTAssertEqual(
            generated,
            committed,
            "Assets/ and StyleAssets.swift disagree — run `make assets`"
        )
    }

    /// A second copy at an old path makes SwiftPM refuse the build with "multiple producers".
    func testTheAssetGeneratorWritesWhereTheAssetsActuallyLive() {
        XCTAssertEqual(AssetEmbedder.defaultOutput, "Sources/kmap/Build/Style/StyleAssets.swift")
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        XCTAssertTrue(FileTools.exists(root.appendingPathComponent(AssetEmbedder.defaultOutput)))
    }
}
