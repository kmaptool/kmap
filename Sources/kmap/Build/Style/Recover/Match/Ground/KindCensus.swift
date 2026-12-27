/// `GroundCensus` for the points, the lines or the areas.
struct KindCensus {
    private struct Name: Hashable {
        let kind: GroundKind
        /// The rules for lines that draw the edge of an area by another tag.
        let edges: [Int]
    }

    typealias Object = (tags: [String: String], cells: [UInt64], meaning: String?, isFilled: Bool?)

    let kind: ElementKind
    let numbers: ObjectNumbers
    let drawn: DrawnCells
    let covered: CoveredGround
    let size: Int
    let stop: StopFlag
    /// By slot, nil for what is not of the kind. One not to be counted has no meaning, but may
    /// share its places.
    let read: @Sendable (Int) -> Object?

    func counts() -> [GroundKind: GroundCount] {
        let parts = Machine.cores
        let found = Lanes.map(parts, lanes: parts) { objects(stride(from: $0, to: size, by: parts)) }
        let names = Array(Set(found.flatMap(\.names)))
        let places = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
        let named = Lanes.map(parts, lanes: parts) { part in
            let given = found[part].names.map { places[$0] ?? 0 }
            return found[part].objects.map { object in
                var object = object
                object.kind = given[object.kind]
                return object
            }
        }
        let sharedKeys = shared(named, among: named)
        let telling = Lanes.map(parts, lanes: parts) { part in named[part].compactMap { judged($0, sharedKeys) } }
        let sharedPlaces = shared(telling, among: named)
        // By place: threads that hash 1 set of numbers wait for each other.
        let counted = Lanes.map(parts, lanes: parts) { part in
            telling[part].reduce(into: [Int: GroundCount]()) { counts, object in
                let isDrawn = object.isHeld || object.telling.contains { !sharedPlaces.contains($0) }
                counts[object.kind, default: GroundCount()]
                    .add(Sighting(count: 1, extent: object.extent), isDrawn: isDrawn, isPiece: object.isPiece)
            }
        }
        return withoutTaken(
            counted.joined().reduce(into: [:]) { counts, part in
                if let name = names[part.key] { counts[name, default: GroundCount()] += part.value }
            }
        )
    }

    /// Without the areas along a line that takes them: where most are missing, of whatever kinds, the map's
    /// own rule for the line ends the reading. A kind is told by its other areas then. One that has none is
    /// not seen to be drawn, and its missing areas count.
    private func withoutTaken(_ counts: [Name: GroundCount]) -> [GroundKind: GroundCount] {
        let along = counts.reduce(into: [Int: GroundCount]()) { along, one in
            for edge in one.key.edges { along[edge, default: GroundCount()] += one.value }
        }
        let taking = Set(along.filter(\.value.isMostlyNowhere).keys)
        var free: [GroundKind: GroundCount] = [:], taken: [GroundKind: GroundCount] = [:]
        for (name, count) in counts {
            if taking.isDisjoint(with: name.edges) {
                free[name.kind, default: GroundCount()] += count
            } else {
                taken[name.kind, default: GroundCount()] += count
            }
        }
        return free.merging(taken) { $0.isTelling || !$0.isUnseen ? $0 : $0 + $1 }
    }

    /// `kind` of the objects is a place in `names`.
    private func objects(_ slots: StrideTo<Int>) -> (names: [Name?], objects: [GroundObject]) {
        var memo = NumberMemo(numbers, kind.onMap)
        var names: [Name?] = [], places: [Name?: Int] = [:]
        var objects: [GroundObject] = []
        for slot in slots {
            if objects.count % RecoverPace.progressStride == 0, stop.isRaised { break }
            guard let (tags, cells, meaning, isFilled) = read(slot) else { continue }
            let extent = kind.extent(of: cells)
            let reading = memo.of(tags, area: kind == .area ? extent : nil)
            var told: Name?
            let given = reading.numbers ?? .none
            if let meaning, given.isCertain, !reading.isLine {
                let kind = GroundKind(
                    tag: meaning,
                    given: given,
                    rule: reading.rule,
                    passed: reading.passed,
                    isSquare: reading.road != nil && GroundKind.isSquare(tags)
                )
                told = Name(kind: kind, edges: numbers.edges(of: reading, meaning))
            }
            let place = places[told] ?? names.count
            if place == names.count {
                places[told] = place
                names.append(told)
            }
            let keys = told == nil ? [] : KeyVertices(cells).cells.filter(covered.holds)
            var object = GroundObject(slot: slot, kind: place, extent: extent, telling: keys)
            object.isFilled = isFilled
            object.isPiece = kind == .area && cells.first != cells.last
            objects.append(object)
        }
        return (names, objects)
    }

    /// Of the places that tell of an object, those that one of another kind has too: a junction
    /// is held by whatever meets there.
    private func shared(_ objects: [[GroundObject]], among all: [[GroundObject]]) -> Set<UInt64> {
        let owners = objects.joined().reduce(into: [UInt64: Int]()) { owners, object in
            for cell in object.telling { owners[cell] = object.kind }
        }
        guard !owners.isEmpty, !stop.isRaised else { return [] }
        let told = CellSet(Array(owners.keys))
        return Lanes.map(all.count, lanes: all.count) { part in
            var shared: Set<UInt64> = []
            for object in all[part] {
                for cell in read(object.slot)?.cells ?? [] where told.contains(cell) {
                    if let owner = owners[cell], owner != object.kind || object.isFilled != nil { shared.insert(cell) }
                }
            }
            return shared
        }
        .reduce(into: []) { $0.formUnion($1) }
    }

    /// Nil where no key vertex is the object's own. Of a small ring the map may keep others.
    private func judged(_ object: GroundObject, _ shared: Set<UInt64>) -> GroundObject? {
        if let isFilled = object.isFilled { return judged(object, isFilled) }
        let own = object.telling.filter { !shared.contains($0) }
        guard !own.isEmpty else { return nil }
        var judged = object
        judged.isHeld = own.contains(where: drawn.holds)
        judged.telling = judged.isHeld ? [] : (read(object.slot)?.cells ?? []).filter(drawn.holds)
        return judged
    }

    /// Nil where the edge of the hole is not drawn either: 2 areas of 1 number may have become 1.
    private func judged(_ object: GroundObject, _ isFilled: Bool) -> GroundObject? {
        guard !object.telling.isEmpty, isFilled || object.telling.allSatisfy(drawn.holds) else { return nil }
        var judged = object
        (judged.isHeld, judged.telling) = (isFilled, [])
        return judged
    }
}
