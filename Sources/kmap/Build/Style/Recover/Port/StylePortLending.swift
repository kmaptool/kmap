import Foundation

extension StylePort.Mapping {
    func lent(_ won: [MapElementKind: [Int: StylePort.Ported]]) -> [MapElementKind: [Int: StylePort.Ported]] {
        var claimed = won
        // A number split off another for 1 grade has the other's picture.
        for number in WidenedNumber.all {
            let (kind, now) = (number.kind, number.now)
            guard let was = number.was, let parent = claimed[kind]?[was],
                let tags = rules.meaning(kind, now)?.tags, !tags.isEmpty,
                tags == rules.meaning(kind, was)?.tags
            else { continue }
            claimed[kind, default: [:]][now] = StylePort.Ported(
                ours: now,
                theirs: parent.theirs,
                kind: kind,
                meaning: parent.meaning,
                witnesses: parent.witnesses,
                width: parent.width,
                weight: parent.weight
            )
        }
        // With their climber, as in kmap's styles, but not that of a climbing gym.
        if claimed[.point]?[FerrataEndPass.code] == nil,
            let climber = claimed[.point]?[ClimbingPass.code], climber.meaning.contains("climbing")
        {
            claimed[.point, default: [:]][FerrataEndPass.code] = StylePort.Ported(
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
