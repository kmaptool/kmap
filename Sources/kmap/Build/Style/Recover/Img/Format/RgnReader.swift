import Foundation

struct RgnReader {
    let data: ImgBytes
    let dataOffset: Int
    let extAreasOffset: Int, extLinesOffset: Int, extPointsOffset: Int

    init(_ raw: Data, tile: String) throws {
        data = ImgBytes(raw)
        guard data.count >= 0x1D else { throw ImgReadError.malformed(tile, "RGN too short") }
        let r = data
        let headerLength = Int(r.u16(at: 0))
        dataOffset = Int(r.u32(at: 0x15))
        if headerLength > 29, data.count >= 0x5D {
            extAreasOffset = Int(r.u32(at: 0x1D))
            extLinesOffset = Int(r.u32(at: 0x39))
            extPointsOffset = Int(r.u32(at: 0x55))
        } else {
            extAreasOffset = 0; extLinesOffset = 0; extPointsOffset = 0
        }
    }

    func read(
        _ division: ImgSubdivision,
        extendedAreasAndPoints: Bool,
        tile: String,
        emit: (ElementKind, Int, [ImgCoord]) throws -> Void
    ) throws {
        var r = data
        // 1 vertex buffer reused for every element of the subdivision; `emit` copies what it
        // keeps.
        var coords: [ImgCoord] = []
        coords.reserveCapacity(256)
        // Pointers to the later sections lead, 1 per section that has something before it.
        let start = dataOffset + division.rgnStart
        let whole = division.rgnEnd - division.rgnStart
        guard start >= 0, whole >= 0, start + whole <= data.count else {
            throw ImgReadError.malformed(tile, "subdivision past the end of RGN")
        }
        r.position = start
        let bounds = RgnSections(&r, division: division, whole: whole)
        func begin(_ offset: Int) -> Int {
            offset == 0 ? start + bounds.headerLength : start + offset
        }
        let indexedOffset = bounds.indexedOffset, lineOffset = bounds.lineOffset
        let areaOffset = bounds.areaOffset
        let pointEnd = bounds.pointEnd, indexedEnd = bounds.indexedEnd
        let lineEnd = bounds.lineEnd, areaEnd = bounds.areaEnd

        // Lines, then polygons, then points: the RGN order.
        if division.hasLines {
            r.position = begin(lineOffset)
            let end = start + lineEnd
            while r.position < end {
                let type = try line(&r, division, polygon: false, tile: tile, into: &coords)
                try wholeRecord(r, tile)
                try emit(.line, type, coords)
            }
        }
        if division.extLinesSize > 0 {
            r.position = extLinesOffset + division.extLinesOffset
            let end = r.position + division.extLinesSize
            while r.position < end {
                let type = try extendedLine(&r, division, polygon: false, tile: tile, into: &coords)
                try wholeRecord(r, tile)
                try emit(.line, type, coords)
            }
        }
        if division.hasAreas {
            r.position = begin(areaOffset)
            let end = start + areaEnd
            while r.position < end {
                let type = try line(&r, division, polygon: true, tile: tile, into: &coords)
                try wholeRecord(r, tile)
                try emit(.area, type, coords)
            }
        }
        if extendedAreasAndPoints, division.extAreasSize > 0 {
            r.position = extAreasOffset + division.extAreasOffset
            let end = r.position + division.extAreasSize
            while r.position < end {
                let type = try extendedLine(&r, division, polygon: true, tile: tile, into: &coords)
                try wholeRecord(r, tile)
                try emit(.area, type, coords)
            }
        }
        if division.hasIndexedPoints || division.hasPoints {
            if division.hasIndexedPoints {
                r.position = begin(indexedOffset)
                try points(&r, division, until: start + indexedEnd, tile: tile, emit: emit)
                try wholeRecord(r, tile)
            }
            if division.hasPoints {
                r.position = begin(0)
                try points(&r, division, until: start + pointEnd, tile: tile, emit: emit)
                try wholeRecord(r, tile)
            }
        }
        if extendedAreasAndPoints, division.extPointsSize > 0 {
            r.position = extPointsOffset + division.extPointsOffset
            let end = r.position + division.extPointsSize
            while r.position < end {
                try extendedPoint(&r, division, tile: tile, emit: emit)
                try wholeRecord(r, tile)
            }
        }
    }

    private func wholeRecord(_ r: ImgBytes, _ tile: String) throws {
        if r.overran { throw ImgReadError.malformed(tile, "an element runs past the end of RGN") }
    }

    private func points(
        _ r: inout ImgBytes,
        _ division: ImgSubdivision,
        until end: Int,
        tile: String,
        emit: (ElementKind, Int, [ImgCoord]) throws -> Void
    ) throws {
        while r.position < end {
            guard r.position + 8 <= data.count else {
                throw ImgReadError.malformed(tile, "point past the end of RGN")
            }
            var type = Int(r.u8()) << 8
            let value = Int(r.u24())
            let hasSubtype = value & 0x800000 != 0
            let dLon = Int32(r.s16()), dLat = Int32(r.s16())
            if hasSubtype { type |= Int(r.u8()) }
            try emit(
                .point,
                type,
                [
                    ImgCoord(
                        lat: division.lat &+ (dLat << Int32(division.shift)),
                        lon: division.lon &+ (dLon << Int32(division.shift))
                    )
                ]
            )
        }
    }

    private func extendedPoint(
        _ r: inout ImgBytes,
        _ division: ImgSubdivision,
        tile: String,
        emit: (ElementKind, Int, [ImgCoord]) throws -> Void
    ) throws {
        guard r.position + 6 <= data.count else {
            throw ImgReadError.malformed(tile, "extended point past the end of RGN")
        }
        var type = Int(r.u8()) << 8
        let b = Int(r.u8())
        type |= 0x10000 + (b & 0x1f)
        let dLon = Int32(r.s16()), dLat = Int32(r.s16())
        if b & 0x20 != 0 { _ = r.u24() }
        if b & 0x80 != 0 { try skipExtraBytes(&r, tile: tile) }
        try emit(
            .point,
            type,
            [
                ImgCoord(
                    lat: division.lat &+ (dLat << Int32(division.shift)),
                    lon: division.lon &+ (dLon << Int32(division.shift))
                )
            ]
        )
    }

    private func line(
        _ r: inout ImgBytes,
        _ division: ImgSubdivision,
        polygon: Bool,
        tile: String,
        into coords: inout [ImgCoord]
    ) throws -> Int {
        guard r.position + 9 <= data.count else {
            throw ImgReadError.malformed(tile, "line past the end of RGN")
        }
        let head = Int(r.u8())
        let type = polygon ? head & 0x7f : head & 0x3f
        let label = Int(r.u24())
        // The extra bit: 1 flag per vertex in the bit stream, for lines.
        let extra = label & 0x400000 != 0
        let dLon = Int32(r.s16()), dLat = Int32(r.s16())
        let length = head & 0x80 == 0 ? Int(r.u8()) : Int(r.u16())
        let base = Int(r.u8())
        guard r.position + length <= data.count else {
            throw ImgReadError.malformed(tile, "bit stream past the end of RGN")
        }
        let stream = r.take(length)
        bitStream(
            from: stream,
            base: base,
            length: length,
            shift: division.shift,
            start: ImgCoord(
                lat: division.lat &+ (dLat << Int32(division.shift)),
                lon: division.lon &+ (dLon << Int32(division.shift))
            ),
            extra: extra,
            extended: false,
            polygon: polygon,
            into: &coords
        )
        return type
    }

    private func extendedLine(
        _ r: inout ImgBytes,
        _ division: ImgSubdivision,
        polygon: Bool,
        tile: String,
        into coords: inout [ImgCoord]
    ) throws -> Int {
        guard r.position + 8 <= data.count else {
            throw ImgReadError.malformed(tile, "extended line past the end of RGN")
        }
        var type = Int(r.u8()) << 8
        let b1 = Int(r.u8())
        let hasExtraBytes = b1 & 0x80 != 0
        let hasLabel = b1 & 0x20 != 0
        type |= 0x10000 + (b1 & 0x1f)
        let dLon = Int32(r.s16()), dLat = Int32(r.s16())
        let l1 = Int(r.u8())
        var length: Int
        if l1 & 0x01 != 0 {
            length = (l1 >> 1) & 0x7f
        } else {
            let l2 = Int(r.u8())
            length = ((l2 << 8) + l1) >> 2
        }
        length -= 1  // the encoded value includes the base byte
        guard length > 0 else { throw ImgReadError.malformed(tile, "empty extended bit stream") }
        let base = Int(r.u8())
        guard r.position + length <= data.count else {
            throw ImgReadError.malformed(tile, "bit stream past the end of RGN")
        }
        let stream = r.take(length)
        bitStream(
            from: stream,
            base: base,
            length: length,
            shift: division.shift,
            start: ImgCoord(
                lat: division.lat &+ (dLat << Int32(division.shift)),
                lon: division.lon &+ (dLon << Int32(division.shift))
            ),
            extra: false,
            extended: true,
            polygon: polygon,
            into: &coords
        )
        if hasLabel { _ = r.u24() }
        if hasExtraBytes { try skipExtraBytes(&r, tile: tile) }
        return type
    }

    /// The attribute bytes after an extended element's geometry, skipped as mkgmap's
    /// RGNFileReader.extractExtraBytes skips them, its 3 tests in its order.
    private func skipExtraBytes(_ r: inout ImgBytes, tile: String) throws {
        guard r.position < data.count else { throw ImgReadError.malformed(tile, "extra bytes past the end") }
        let b1 = r.u8()
        if b1 & 0xe0 != 0 {
            // Varying length, ending on 0x01.
            var b: UInt8
            repeat {
                guard r.position < data.count else { throw ImgReadError.malformed(tile, "extra bytes past the end") }
                b = r.u8()
            } while b != 0x01
        } else if b1 & 0xa0 != 0 {
            _ = r.u8(); _ = r.u8()
        } else if b1 & 0x80 != 0 {
            _ = r.u8()
        }
    }

    private func bitStream(
        from offset: Int,
        base: Int,
        length: Int,
        shift: Int,
        start: ImgCoord,
        extra: Bool,
        extended: Bool,
        polygon: Bool,
        into out: inout [ImgCoord]
    ) {
        out.removeAll(keepingCapacity: true)
        out.append(start)
        guard length > 0 else { return }
        var xbase = 2
        var n = base & 0xf
        xbase += n <= 9 ? n : 2 * n - 9
        n = (base >> 4) & 0xf
        var ybase = 2
        ybase += n <= 9 ? n : 2 * n - 9

        var bits = ImgBitReader(data.bytes, from: offset, length: length)
        var xneg = false
        let xsame = bits.get1()
        if xsame { xneg = bits.get1() } else { xbase += 1 }
        var yneg = false
        let ysame = bits.get1()
        if ysame { yneg = bits.get1() } else { ybase += 1 }
        if extended { _ = bits.get1() }
        if extra { _ = bits.get1() }

        var lat = start.lat, lon = start.lon
        let need = (extra ? 1 : 0) + xbase + ybase
        while bits.position <= 8 * length - need {
            var dx: Int
            if xsame {
                dx = bits.get(xbase)
                if xneg { dx = -dx }
            } else {
                dx = bits.sget2(xbase)
            }
            var dy: Int
            if ysame {
                dy = bits.get(ybase)
                if yneg { dy = -dy }
            } else {
                dy = bits.sget2(ybase)
            }
            var isNode = false
            if extra { isNode = bits.get1() }
            // An escape-coded delta may ask past the record; the stream is over.
            if bits.overran { break }
            // Trailing 0 bits of the stream would read as 1 more vertex.
            if !isNode && dx == 0 && dy == 0 { continue }
            lat = lat &+ Int32(truncatingIfNeeded: dy << shift)
            lon = lon &+ Int32(truncatingIfNeeded: dx << shift)
            out.append(ImgCoord(lat: lat, lon: lon))
        }
        if polygon { out.append(out[0]) }
    }
}
