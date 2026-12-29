import XCTest

@testable import kmap

final class MkgmapCharsetProbeTests: XCTestCase {
    /// mkgmap takes the first `CodePage=` line for a charset. A note behind the number, or 0, makes
    /// it fail unless a coding line is before.
    func testACodePageLineMkgmapCannotProbeIsKnown() {
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=1252 ;western\n[end]"))
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=0\n[end]"))
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=1252\n[end]"))
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "; -*- coding: UTF-8 -*-\n[_id]\nCodePage=1252 ;western\n[end]"))
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage = 1252 ;western\n[end]"), "not the probe's line")
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=01252\n[end]"), "octal to Java")
        XCTAssertTrue(
            MkgmapCharsetProbe.fails(on: "; -*- mode: typ; coding: utf-8 -*-\n[_id]\nCodePage=1252 ;x\n[end]"),
            "the probe knows only `-*- coding:`"
        )
        XCTAssertEqual(
            MkgmapCharsetProbe.withPlainCodePage("[_id]\nCodePage=1257 ; Baltic\n[end]"),
            "[_id]\nCodePage=1257\n[end]"
        )
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=cp1251\n[end]"), "a name Java reads")
        for bad in ["cp65001", "cp+1251", "cp01251"] {
            XCTAssertTrue(MkgmapCharsetProbe.fails(on: "[_id]\nCodePage=\(bad)\n[end]"), bad)
        }
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "; -*- coding: utf-8-unix -*-\n[_id]\n[end]"))
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "; -*- coding: -*-\n[_id]\n[end]"), "an empty name")
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "; -*- coding: koi8-r -*-\n[_id]\n[end]"))
        XCTAssertTrue(
            MkgmapCharsetProbe.fails(on: "; -*- coding: utf-8\t-*-\n[_id]\nCodePage=1252 ;x\n[end]"),
            "the probe cuts its charset at a space only"
        )
    }

    /// A copy with the bytes of the original does not declare UTF-8. Its coding line gets the name
    /// in Java, or is removed.
    func testACopysCodingLineIsMendedForMkgmap() {
        XCTAssertEqual(
            MkgmapCharsetProbe.withCodingLine("; -*- coding: koi8-r; mode: typ -*-\n[_id]\n[end]"),
            "; -*- coding: koi8-r -*-\n[_id]\n[end]"
        )
        XCTAssertEqual(
            MkgmapCharsetProbe.withCodingLine("; -*- coding: latin-2 -*-\n[_id]\n[end]"),
            "; -*- coding: iso-8859-2 -*-\n[_id]\n[end]",
            "Emacs's name as Java's"
        )
        XCTAssertEqual(
            MkgmapCharsetProbe.withCodingLine("; -*- coding: latin2 -*-\n[_id]\n[end]"),
            "; -*- coding: latin2 -*-\n[_id]\n[end]",
            "a name Java may read stays, as it would in the original"
        )
        XCTAssertEqual(
            MkgmapCharsetProbe.withCodingLine("; -*- coding: ;; -*-\n[_id]\n[end]"),
            "[_id]\n[end]",
            "no name"
        )
        XCTAssertEqual(
            MkgmapCharsetProbe.withCodingLine("; -*- coding: cp1251 -*-\n[_id]\n[end]"),
            "; -*- coding: cp1251 -*-\n[_id]\n[end]"
        )
    }

    /// Java trims only control characters and the space, so a no-break space is part of the name.
    func testANoBreakSpaceBeforeTheCodingNameIsInIt() {
        XCTAssertTrue(MkgmapCharsetProbe.fails(on: "; -*- coding:\u{00A0}utf-8 -*-\n[_id]\n[end]"))
    }

    /// A valid name that Java may have passes, as in the original.
    func testCharsetNamesTripOnlyWhereJavaIsKnownToRefuseThem() {
        func trips(_ name: String) -> Bool {
            MkgmapCharsetProbe.fails(on: "; -*- coding: \(name) -*-\n[_id]\n[end]")
        }
        for good in ["koi8", "latin2", "windows-874", "gbk", "iso-8859-5"] { XCTAssertFalse(trips(good), good) }
        for bad in ["iso-8859-14", "latin-2", "utf-8-unix", "cp65001"] { XCTAssertTrue(trips(bad), bad) }
        XCTAssertFalse(MkgmapCharsetProbe.fails(on: "; -*- coding: koi8-r\t\n[_id]\n[end]"), "trimmed at the end")
    }
}
