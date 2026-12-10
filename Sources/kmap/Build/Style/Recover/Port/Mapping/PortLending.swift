import Foundation

/// Numbers no picture was seen for take the picture of the number they were split off or stand in
/// for.
struct PortLending {
    let rules: RuleSetIndex

    func lent(_ won: [MapElementKind: [Int: PortedCode]]) -> [MapElementKind: [Int: PortedCode]] {
        var claimed = won
        // A number split off another for 1 grade has the other's picture.
        for number in WidenedNumber.all {
            let (kind, now) = (number.kind, number.now)
            guard let was = number.was, let parent = claimed[kind]?[was],
                let tags = rules.meaning(kind, now)?.tags, !tags.isEmpty,
                tags == rules.meaning(kind, was)?.tags
            else { continue }
            claimed[kind, default: [:]][now] = PortedCode(
                ours: now,
                theirs: parent.theirs,
                kind: kind,
                meaning: parent.meaning,
                witnesses: parent.witnesses,
                width: parent.width,
                weight: parent.weight
            )
        }
        // Their climber, as in kmap's styles, but not a climbing gym's.
        if claimed[.point]?[FerrataEndPass.code] == nil,
            let climber = claimed[.point]?[ClimbingPass.code], climber.meaning.contains("climbing")
        {
            claimed[.point, default: [:]][FerrataEndPass.code] = PortedCode(
                ours: FerrataEndPass.code,
                theirs: climber.theirs,
                kind: .point,
                meaning: climber.meaning,
                witnesses: climber.witnesses,
                width: nil,
                weight: climber.weight
            )
        }

        return claimed
    }
}
