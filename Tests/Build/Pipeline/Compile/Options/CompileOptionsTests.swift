import XCTest

@testable import kmap

final class CompileOptionsTests: MapOptionsTestCase {
    private let source = """
        [_polygon]
        Type=0x4b
        Xpm="2 2 1 1"
        "  c #00FF00"
        [end]
        [_polygon]
          Type=0x50
        Xpm="2 2 2 1"
        "! c none"
        "  c #008000"
        [end]
        """

    /// The packing run builds it over every tile.
    func testTheIndexIsLeftToThePackingRun() {
        let options = compile(context())
        XCTAssertFalse(options.contains("--index"))
        XCTAssertFalse(options.contains("--split-name-index"))
        XCTAssertTrue(options.contains("--poi-address"), "the tiles still carry their addresses")
        XCTAssertEqual(options.filter { $0.hasPrefix("--code-page=") }.count, 1)
    }

    func testHouseNumbersGoWithTheIndexOnly() {
        for index in [true, false] {
            let options = compile(
                context {
                    $0.houseNumbers = true
                    $0.searchIndex = index
                }
            )
            XCTAssertEqual(options.contains("--housenumbers"), index)
        }
    }

    /// mkgmap refuses an option its help does not list, even one it reads.
    func testEveryOptionPassedIsOneMkgmapKnows() throws {
        let flat = context(), high = context { $0.demLayer = true }, relief = Relief(high.recipe)
        Paths.ensure(high.recipe.workDirectory)
        try FileTools.write(Data(), to: relief.outline.file)
        var passed = compile(flat) + compile(high)
        passed += DEMOptions(recipe: high.recipe, relief: relief).all([scratch], runIn: scratch)
        passed += gmap(flat, demCells: [scratch]).options(tiles: [])
        for mode in ["--gmapi", "--gmapsupp"] {
            passed += pack(flat).arguments(mode: mode, areaName: "here", outputDir: scratch, inputs: [])
        }
        let names = Set(passed.filter { $0.hasPrefix("--") }.map { String($0.dropFirst(2).prefix { $0 != "=" }) })
        XCTAssertTrue(names.isSuperset(of: ["family-id", "gmapsupp", "gmapi", "dem", "dem-poly"]), "\(names.sorted())")
        XCTAssertEqual(names.subtracting(MkgmapOptionNames.known), [])
    }

    func testWithoutTheCoastlinesTheSeaIsMadeOfTheExtract() {
        let sea = compile(context { $0.generateSea = true }).filter { $0.contains("sea") }
        XCTAssertEqual(sea.contains { $0.hasPrefix("--precomp-sea=") }, FileTools.exists(Paths.seaData))
        XCTAssertEqual(sea.contains { $0.contains("floodblocker") }, !FileTools.exists(Paths.seaData))
        XCTAssertEqual(compile(context { $0.generateSea = false }).filter { $0.contains("sea") }, [])
    }

    func testAHatchIsFoundWithEveryLineEnding() {
        XCTAssertEqual(CompileOptions.hatchedPolygons(inSource: source), ["0x50"])
        let crlf = source.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(CompileOptions.hatchedPolygons(inSource: crlf), ["0x50"])
    }

    /// The point after the solid fill is not a part of it.
    func testAHatchIsFoundAsMkgmapReadsTheBlocks() {
        let text = """
            [_Polygon]
            Type=0x50
            Xpm="2 2 2 1"
            "! c none"
            "  c #008000"
            [_polygon]
            Type=0x01
            Xpm="2 2 1 1"
            "  c #FF0000"
            [_point]
            Type=0x2f00
            DayXpm="1 1 2 1"
            "a c none"
            "b c #000000"
            "a"
            [end]
            """
        XCTAssertEqual(CompileOptions.hatchedPolygons(inSource: text), ["0x50"])
    }

    func testRoutingAndLabelsFollowTheRecipe() {
        let with = compile(
            context {
                $0.routable = true
                $0.nameTagList = "name:fr,name"
            }
        )
        XCTAssertTrue(with.contains("--route"))
        XCTAssertTrue(with.contains("--name-tag-list=name:fr,name"))
        let without = compile(context { $0.routable = false })
        XCTAssertFalse(without.contains("--route"))
        XCTAssertFalse(without.contains { $0.hasPrefix("--name-tag-list") })
    }

    #if !os(Windows)
    func testTheOptionsOfThePatchGoToAPatchedMkgmapAlone() throws {
        let typ = TypAugment.Result(
            url: scratch.appendingPathComponent("none.typ"),
            added: [],
            refusal: nil,
            shapeLift: "--x-shape-lift=0x55>0x5c:0x59"
        )
        for patched in [false, true] {
            let mkgmap = try StandInMkgmap(in: try scratchFolder(), patched: patched), recipe = context().recipe
            let options = CompileOptions(
                recipe: recipe,
                patched: mkgmap.toolchain.mkgmapIsPatched,
                map: MapOptions(recipe: recipe, copyright: nil),
                dem: [],
                typ: typ,
                rules: nil,
                outputDir: scratch,
                tiles: [recipe.coverage]
            )
            .all()
            XCTAssertEqual(options.contains("--x-shape-lift=0x55>0x5c:0x59"), patched)
            XCTAssertEqual(options.contains { $0.hasPrefix("--x-shape-clip-overlap=") }, patched)
        }
    }
    #endif
}
