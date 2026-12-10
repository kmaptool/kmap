import Foundation

/// Where each plain kind's records lie in a subdivision's RGN slice: up to 3 u16 offsets open it,
/// and each section ends where the next begins.
struct RgnSections {
    var headerLength = 0
    var indexedOffset = 0, lineOffset = 0, areaOffset = 0
    var pointEnd = 0, indexedEnd = 0, lineEnd = 0, areaEnd = 0

    init(_ r: inout ImgBytes, division: ImgSubdivision, whole: Int) {
        if division.hasIndexedPoints && division.hasPoints {
            indexedOffset = Int(r.u16()); headerLength += 2
        }
        if division.hasLines && (division.hasPoints || division.hasIndexedPoints) {
            lineOffset = Int(r.u16()); headerLength += 2
        }
        if division.hasAreas
            && (division.hasPoints || division.hasIndexedPoints || division.hasLines)
        {
            areaOffset = Int(r.u16()); headerLength += 2
        }
        if division.hasPoints {
            pointEnd =
                division.hasIndexedPoints
                ? indexedOffset
                : division.hasLines
                    ? lineOffset
                    : division.hasAreas ? areaOffset : whole
        }
        if division.hasIndexedPoints {
            indexedEnd =
                division.hasLines
                ? lineOffset
                : division.hasAreas ? areaOffset : whole
        }
        if division.hasLines { lineEnd = division.hasAreas ? areaOffset : whole }
        if division.hasAreas { areaEnd = whole }
    }
}
