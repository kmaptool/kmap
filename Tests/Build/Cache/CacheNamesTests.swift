import XCTest

@testable import kmap

final class CacheNamesTests: XCTestCase {
    func testOnlyKmapsOwnNamesAreItsOwn() {
        let own: [(CacheFolderKind, [String])] = [
            (.elevationTop, ["viewfinderHgtIndex_1.txt", "hgtIndex_1_v3.0.txt"]),
            (
                .source,
                [
                    "N54E019.hgt", "S01W123.hgt", "N54E019.tif", "N54E019.v1.2.sea", "N54E019.sea", "N54E019.v1.2.out",
                    "N54E019.hgt.1a2b3c4d.part"
                ]
            ),
            (
                .viewfinder,
                [
                    "N54E019.hgt", "download-1a2b3c4d.zip", "download-1a2b3c4d.zip.part0",
                    "download-1a2b3c4d.zip.layout", "unpack-1a2b3c4d"
                ]
            ),
            (.tifs, ["N54E019.tif", "N54E019.assembling", "N54E019.assembling.part0", "N54E019.assembling.layout"]),
            (.chunks, ["0-100.deflate", "0-9000.deflate.part0", "12-3.deflate.layout"]),
            (
                .extracts,
                [
                    "andorra.osm.pbf", "andorra.osm.pbf.stamp", "austria.osm.pbf.layout", "austria.osm.pbf.part0",
                    "russia.osm.pbf.new.part3", "russia.osm.pbf.new.layout", "monaco.osm.pbf.suspect",
                    "monaco.osm.pbf.stamp.suspect"
                ]
            )
        ]
        let other: [(CacheFolderKind, [String])] = [
            (.elevationTop, ["N54E019.hgt", "notes.txt", "notes.old"]),
            (
                .source,
                [
                    "download-receipt.pdf", "report.hgt.bak", "Installer.sea", "._N54E019.hgt", "N54E019.hgt.bak",
                    "unpack-2026", "photo.jpg", "N5E019.hgt", "X54E019.hgt", "n54e019.hgt",
                    "download-1a2b3c4d.zip.notes.txt", "0-100.deflate", "download-1a2b3c4d.zip", "unpack-1a2b3c4d"
                ]
            ),
            (.viewfinder, ["download-1a2b3c4d.zipper", "download-1a2b3c4d.zip.bak", "unpack-2026"]),
            (.tifs, ["N05E005.hgt", "download-1a2b3c4d.zip", "1-2.deflate", "N54E019.assembling.notes"]),
            (.chunks, ["N07E007.tif", "1-2-3.deflate", "-1.deflate", "1-2.DEFLATE", "1-2.deflate.part"]),
            (
                .extracts,
                [
                    "my.osm.pbf.backup", ".osm.pbf", "._x.osm.pbf", "x.osm.pbfx", "map.osm.pbf~",
                    "x.osm.pbf.part\u{FF11}", "notes.txt", "x.osm.pbf.partial"
                ]
            )
        ]
        // A killed kmap sets files aside under its own names.
        for (kind, name) in [(CacheFolderKind.source, "N54E019.hgt"), (.extracts, "andorra.osm.pbf")] {
            let aside = SideNames.aside(URL(fileURLWithPath: "/" + name)).lastPathComponent
            XCTAssertTrue(CacheNames.isOwn(aside, in: kind), aside)
            XCTAssertFalse(CacheNames.isOwn(name + ".old", in: kind), name)
        }
        for (kind, names) in own {
            for name in names { XCTAssertTrue(CacheNames.isOwn(name, in: kind), "\(kind) \(name)") }
        }
        for (kind, names) in other {
            for name in names { XCTAssertFalse(CacheNames.isOwn(name, in: kind), "\(kind) \(name)") }
        }
    }
}
