import Foundation

/// Names the areas of a node in 16 bits. Filled by 1 thread and only read once shared, hence
/// all that is unchecked.
final class AreaNames: @unchecked Sendable {
    static let outside = UInt16.max
    static let mostAreas = Int(bandFlag) - 1

    private static let setFlag: UInt16 = 0x8000
    private static let bandFlag: UInt16 = 0x4000
    /// The last number would spell `outside`.
    private static let mostSets = Int(outside & ~setFlag)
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

    /// For `area(at:)`, where the value is not single.
    func places(of value: UInt16, forShape: Bool) -> Range<Int> {
        assert(!Self.isSingle(value), "a single area has no places")
        if value == Self.outside { return 0..<0 }
        if value & Self.setFlag != 0 { return sets[Int(value & ~Self.setFlag)] }
        let band = bands[Int(value & ~Self.bandFlag)]
        return forShape ? band.shape : band.strict
    }

    /// 1 at a time: handing `stored` out would have the workers contend for its count.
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
