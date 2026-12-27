import Foundation

/// Every picture offered for each number of ours.
struct PortOffers {
    private typealias Pair = (ours: Int, picture: TheirRung, width: Int?)
    /// The numbers of like objects of a meaning: with a picture, with none, and those that these
    /// objects do not tell of.
    private typealias Evidence = (
        tag: String, own: Int?, pairs: [Pair], bare: [Int], unknown: [Int], amount: Double
    )

    let mapping: PortMapping

    /// Summed over its meanings: rail and disused rail are 1 picture. First from the objects that the
    /// rules are certain to give the number, then from those they may. A number that no object has
    /// takes the picture that its meaning has at its zooms.
    func all() -> [MapElementKind: [Int: [Int: PortOffer]]] {
        Dictionary(
            uniqueKeysWithValues: MapElementKind.allCases.map { kind in
                var offers: [Int: [Int: PortOffer]] = [:]
                // With an offer, left to the receiver or not drawn.
                var settled = mapping.undrawn[kind]?.numbers ?? []
                var ballots: [Int: NumberBallot] = [:], untold: [String: Set<Int>] = [:]
                for certain in [true, false] {
                    let evidence = ofObjects(kind, certain: certain)
                    for (tag, own, pairs, bare, unknown, amount) in evidence {
                        for (numbers, verdict) in [
                            (pairs.map(\.ours), BallotVerdict.picture), (bare, .bare), (unknown, .unknown)
                        ] {
                            for number in numbers {
                                ballots[number, default: NumberBallot()].add(verdict, amount, isOwn: number == own)
                            }
                        }
                        untold[tag, default: []].formUnion(unknown)
                    }
                    let told = ballots.filter { !settled.contains($0.key) && $0.value.verdict != .unknown }
                    for (tag, _, pairs, _, _, _) in evidence {
                        add(pairs.filter { told[$0.ours]?.verdict == .picture }, tag, kind, to: &offers)
                    }
                    settled.formUnion(told.keys)
                }
                let known = offers
                for (tag, rungs) in (mapping.theirs[kind] ?? [:]).sorted(by: { $0.key < $1.key }) {
                    let numbers = (mapping.ourCodes[kind]?[tag] ?? []).union(untold[tag] ?? [])
                    add(guesses(tag, rungs, kind, of: numbers, settled: settled, known: known), tag, kind, to: &offers)
                }
                return (kind, offers.mapValues(Self.shown))
            }
        )
    }

    /// A number may be shared by a meaning with a picture and 1 that is blank.
    private static func shown(_ offers: [Int: PortOffer]) -> [Int: PortOffer] {
        let pictures = offers.filter { $0.value.look == .picture }, blank = offers.filter { $0.value.look != .picture }
        let isPicture = TheirLook.isPicture(
            seen: pictures.values.reduce(0) { $0 + $1.amount },
            bare: blank.values.reduce(0) { $0 + $1.amount }
        )
        return isPicture ? pictures : blank
    }

    private func ofObjects(_ kind: MapElementKind, certain: Bool) -> [Evidence] {
        (mapping.shares[kind] ?? [:]).sorted { $0.key < $1.key }.flatMap { tag, shares -> [Evidence] in
            let totals = totals(of: tag, kind)
            return shares.filter { $0.ruled.isCertain == certain }.compactMap { ruled, rungs -> Evidence? in
                guard let ladder = ladder(rungs, tag, kind, totals: totals) else { return nil }
                let numbers = ruled.numbers.sorted { precedes($0, $1, kind, own: ruled.own) }
                let pairs = paired(numbers, with: ladder, kind, own: ruled.own)
                    .filter { !isClaimedLayer($0.ours, kind) }
                // At zooms that a number with a picture draws, one without is left so: a mark on an
                // icon is no 2nd icon. At other zooms the meaning tells.
                let drawn = pairs.map { reach($0.ours, kind) }
                let paired = Set(pairs.map(\.ours))
                let left = numbers.filter { !paired.contains($0) && !isClaimedLayer($0, kind) }
                let bare = left.filter { number in
                    pairs.isEmpty || drawn.contains { $0.covers(reach(number, kind)) }
                }
                let amount = rungs.map { $0.seen.amount(kind) }.max() ?? 0
                return (tag, ruled.own, pairs, bare, left.filter { !bare.contains($0) }, amount)
            }
        }
    }

    /// For the numbers of the meaning that no object has: their picture of the same number, else that
    /// of the number of the closest zooms, else rung by rung.
    private func guesses(
        _ tag: String,
        _ rungs: [TheirRung],
        _ kind: MapElementKind,
        of numbers: Set<Int>,
        settled: Set<Int>,
        known: [Int: [Int: PortOffer]]
    ) -> [Pair] {
        let numbers = numbers.sorted { precedes($0, $1, kind) }
        let unseen = numbers.filter { !settled.contains($0) }
        guard !unseen.isEmpty, let ladder = ladder(rungs, tag, kind, totals: totals(of: tag, kind)) else { return [] }
        let kin = numbers.compactMap { number -> (reach: ZoomReach, picture: TheirRung)? in
            let picture = ladder.max { a, b in
                (known[number]?[a.code]?.weight ?? 0, b.code) < (known[number]?[b.code]?.weight ?? 0, a.code)
            }
            guard let picture, known[number]?[picture.code] != nil else { return nil }
            return (reach(number, kind), picture)
        }
        guard !kin.isEmpty else {
            // Which of 2 numbers of the same zooms an object has is not known: 1 picture for both.
            let alike = Dictionary(grouping: numbers) { reach($0, kind) }
            let first = numbers.filter { alike[reach($0, kind)]?.first == $0 }
            var pairs = paired(first, with: ladder, kind)
            // Beyond their ladder ours repeat its coarsest picture.
            if let far = ladder.last {
                let rest = first.filter { number in !pairs.contains { $0.ours == number } }
                pairs += rest.flatMap { paired([$0], with: [far], kind) }
            }
            return pairs.flatMap { ours, picture, width in
                (alike[reach(ours, kind)] ?? []).filter(unseen.contains).map { ($0, picture, width) }
            }
        }
        return unseen.flatMap { number -> [Pair] in
            if let same = ladder.first(where: { $0.code == number }) { return paired([number], with: [same], kind) }
            let mine = reach(number, kind)
            let closest = kin.min { mine.distance(to: $0.reach) < mine.distance(to: $1.reach) }
            return closest.map { paired([number], with: [$0.picture], kind) } ?? []
        }
    }

    private func add(
        _ pairs: [Pair],
        _ tag: String,
        _ kind: MapElementKind,
        to offers: inout [Int: [Int: PortOffer]]
    ) {
        for (ours, picture, width) in pairs {
            offers[ours, default: [:]][picture.code, default: PortOffer(look: picture.look)]
                .add(tag, picture.seen, kind, width: width)
        }
    }

    private func totals(of tag: String, _ kind: MapElementKind) -> [Int: Sighting] {
        Dictionary(uniqueKeysWithValues: (mapping.theirs[kind]?[tag] ?? []).map { ($0.code, $0.seen) })
    }

    /// The pictures of theirs that are zooms of the meaning, from the closest out. Empty where
    /// their map leaves the meaning to the receiver, nil where it was seen too little.
    private func ladder(
        _ rungs: [TheirRung],
        _ tag: String,
        _ kind: MapElementKind,
        totals: [Int: Sighting]
    ) -> [TheirRung]? {
        // Claimed buildings were matched 1 by 1 and are no stray.
        let told = tag == StylePort.claimedBuilding
        let own = rungs.filter {
            guard mapping.underlays[kind]?.contains($0.code) != true else { return false }
            let total = (totals[$0.code] ?? $0.seen).count
            return told || !mapping.isStray($0.code, kind, total) || total >= PortThresholds.fewestIfStray
        }
        guard !own.isEmpty else { return nil }
        let pictures = own.filter { $0.look == .picture }, bare = own.filter { $0.look != .picture }
        let isPicture = TheirLook.isPicture(
            seen: pictures.map { $0.seen.amount(kind) }.max() ?? 0,
            bare: bare.map { $0.seen.amount(kind) }.max() ?? 0
        )
        let shown = isPicture ? pictures : bare
        let best = shown.max { ($0.seen.amount(kind), $0.finest) < ($1.seen.amount(kind), $1.finest) }
        // How closely the picture goes with these objects: 1 seen on many others too, as the arrows of
        // all one-way roads, tells less of them. The square of the cosine, but for what all share.
        func fit(_ rung: TheirRung) -> Double {
            let amount = rung.seen.amount(kind)
            let all = mapping.seen[PortKeys.key(kind, rung.code)]?.amount(kind) ?? 0
            return amount * amount / max(all, amount, 1)
        }
        // One on fewer of these objects than another of the same zooms lies over it.
        let most = Dictionary(grouping: shown, by: \.finest).mapValues { alike in
            (amount: alike.map { $0.seen.amount(kind) }.max() ?? 0, count: alike.map(\.seen.count).max() ?? 0)
        }
        func isOnMost(_ rung: TheirRung) -> Int {
            guard let most = most[rung.finest] else { return 0 }
            return rung.seen.amount(kind) >= DeriveThresholds.purity * most.amount
                || Double(rung.seen.count) >= DeriveThresholds.purity * Double(most.count) ? 1 : 0
        }
        return
            shown
            .filter { rung in
                guard let best, rung.look != .device else { return false }
                // Closer in most objects are still there, further out few are.
                let share = rung.finest > best.finest ? PortThresholds.most : PortThresholds.rungShare
                return rung.seen.amount(kind) >= share * best.seen.amount(kind)
            }
            // Their code last, so equal rungs keep 1 order.
            .sorted {
                ($0.finest, isOnMost($0), fit($0), $0.seen.extent, $0.code)
                    > ($1.finest, isOnMost($1), fit($1), $1.seen.extent, $1.code)
            }
    }

    /// Rung by rung from the closest zoom out. Of the rungs taken, one that begins further out goes
    /// to a number that does: the floor of a wood, and the leaves over it.
    private func paired(
        _ numbers: [Int],
        with ladder: [TheirRung],
        _ kind: MapElementKind,
        own: Int? = nil
    ) -> [Pair] {
        guard let far = ladder.last else { return [] }
        let taken = ladder.prefix(numbers.count).sorted {
            ($0.finest, $0.coarsest, $0.seen.amount(kind), $0.code)
                > ($1.finest, $1.coarsest, $1.seen.amount(kind), $1.code)
        }
        var left = taken, pictures: [Int: TheirRung] = [:]
        // Of the same objects the same number is the same thing.
        for ours in numbers {
            if let at = left.firstIndex(where: { $0.code == ours }) { pictures[ours] = left.remove(at: at) }
        }
        // Where there are fewer pictures than numbers, the object's own is not passed over.
        let rest = numbers.filter { pictures[$0] == nil }
        let chosen = Set((rest.filter { $0 == own } + rest.filter { $0 != own }).prefix(left.count))
        for ours in rest where chosen.contains(ours) {
            // Of those of the same zooms the one that goes with the number elsewhere too.
            let alike = left.prefix { $0.finest == left[0].finest && $0.coarsest == left[0].coarsest }
            let bonds = alike.map { mapping.bonds[kind]?.strength(ours, $0.code) ?? 0 }
            pictures[ours] = left.remove(at: bonds.indices.max { (bonds[$0], $1) < (bonds[$1], $0) } ?? 0)
        }
        return numbers.compactMap { ours in
            guard let picture = pictures[ours] else { return nil }
            // A line pinned to no band draws at every zoom the rule reaches: the near rung's
            // picture, the far rung's width.
            let spreads = kind == .line && reach(ours, kind).finest == PortThresholds.everyZoom
            let widths = [picture, far].compactMap { mapping.theirTyp?.section(kind, $0.code)?.lineWidth }
            return (ours, picture, spreads ? widths.min() : nil)
        }
    }

    /// Ours from the closest zoom out; of 2 drawn at the same zooms the object's own, else the
    /// lower, is the first.
    private func precedes(_ a: Int, _ b: Int, _ kind: MapElementKind, own: Int? = nil) -> Bool {
        let (x, y) = (reach(a, kind), reach(b, kind))
        return (x.finest, x.coarsest, a == own ? 1 : 0, b) > (y.finest, y.coarsest, b == own ? 1 : 0, a)
    }

    /// Claimed buildings are matched on their own.
    private func isClaimedLayer(_ number: Int, _ kind: MapElementKind) -> Bool {
        kind == .polygon && number == ClaimedBuildingPass.code
    }

    private func reach(_ number: Int, _ kind: MapElementKind) -> ZoomReach {
        mapping.reach[kind]?[number]
            ?? ZoomReach(finest: GarminGrid.fullResolution, coarsest: GarminGrid.fullResolution)
    }
}
