import Foundation

/// Names the areas of a node in 16 bits. Filled by 1 thread and only read once shared, so it has no
/// lock.
final class AreaNames: @unchecked Sendable {
    /// Of a node in no area, on no side of them all.
    static let outside = outside(on: [])
    static let mostAreas = Int(bandFlag) - 1

    private static let setFlag: UInt16 = 0x8000
    private static let bandFlag: UInt16 = 0x4000
    /// With the sides in the lowest 4 bits.
    private static let outsideFlag: UInt16 = 0xffe0
    private static let sidesMask: UInt16 = 0xf
    /// The next number would be `outside`.
    private static let mostSets = Int(outsideFlag & ~setFlag)
    private static let mostBands = Int(bandFlag)

    /// Out of numbers: the caller refuses the split.
    private(set) var isFull = false

    private var setNames: [AreaHits: UInt16] = [:]
    private var bandNames: [AreaBand: UInt16] = [:]
    @exclusivity(unchecked) private var stored: [UInt16] = []
    @exclusivity(unchecked) private var sets: [Range<Int>] = []
    @exclusivity(unchecked) private var bands: [(strict: Range<Int>, shape: Range<Int>)] = []

    /// Whether the value is an area's own number.
    @inline(__always)
    static func isSingle(_ value: UInt16) -> Bool { value & (setFlag | bandFlag) == 0 }

    /// Whether a node of the value is in the band of an area that it is not in.
    @inline(__always)
    static func isInABand(_ value: UInt16) -> Bool { value & (setFlag | bandFlag) == bandFlag }

    static func outside(on sides: MapSides) -> UInt16 { outsideFlag | UInt16(sides.rawValue) }

    @inline(__always)
    static func isOutside(_ value: UInt16) -> Bool { value & ~sidesMask == outsideFlag }

    /// Nil for a value of areas.
    static func sides(of value: UInt16) -> MapSides? {
        isOutside(value) ? MapSides(rawValue: UInt8(value & sidesMask)) : nil
    }

    func name(_ hits: AreaHits) -> UInt16 {
        if let known = setNames[hits] { return known }
        guard sets.count < Self.mostSets else { return refuse() }
        let name = UInt16(sets.count) | Self.setFlag
        sets.append(store(hits))
        setNames[hits] = name
        return name
    }

    func name(_ band: AreaBand) -> UInt16 {
        if let known = bandNames[band] { return known }
        guard bands.count < Self.mostBands else { return refuse() }
        let name = UInt16(bands.count) | Self.bandFlag
        bands.append((store(band.strict), store(band.shape)))
        bandNames[band] = name
        return name
    }

    func areas(_ value: UInt16) -> [UInt16] {
        Self.isSingle(value) ? [value] : places(of: value, forShape: false).map(area)
    }

    /// Those whose band it is in. None outside.
    func shapeAreas(_ value: UInt16) -> AreaHits {
        var hits = AreaHits()
        if Self.isSingle(value) {
            hits.add(value)
        } else {
            for place in places(of: value, forShape: true) { hits.add(area(at: place)) }
        }
        return hits
    }

    /// For `area(at:)`, where the value is not single.
    func places(of value: UInt16, forShape: Bool) -> Range<Int> {
        assert(!Self.isSingle(value), "a single area has no places")
        if Self.isOutside(value) { return 0..<0 }
        if value & Self.setFlag != 0 { return sets[Int(value & ~Self.setFlag)] }
        let band = bands[Int(value & ~Self.bandFlag)]
        return forShape ? band.shape : band.strict
    }

    /// Whether what is straight between 2 nodes meets no areas but theirs: they are in 1, bands aside,
    /// or on 1 side of them all.
    func areTogether(_ one: UInt16, _ other: UInt16) -> Bool {
        if let sides = Self.sides(of: one), let others = Self.sides(of: other) {
            return !sides.isDisjoint(with: others)
        }
        if Self.isOutside(one) || Self.isOutside(other) { return false }
        if one == other { return true }
        switch (Self.isSingle(one), Self.isSingle(other)) {
        case (true, true): return false
        case (true, false): return places(of: other, forShape: false).contains { area(at: $0) == one }
        case (false, true): return places(of: one, forShape: false).contains { area(at: $0) == other }
        case (false, false):
            let others = places(of: other, forShape: false)
            return places(of: one, forShape: false).contains { place in
                others.contains { area(at: $0) == area(at: place) }
            }
        }
    }

    /// 1 at a time: with the whole of `stored`, the workers would contend for its reference count.
    func area(at place: Int) -> UInt16 { stored[place] }

    private func store(_ hits: AreaHits) -> Range<Int> {
        let start = stored.count
        stored.append(contentsOf: hits.sorted)
        return start..<stored.count
    }

    private func refuse() -> UInt16 {
        isFull = true
        return Self.outside
    }
}
