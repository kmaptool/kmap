/// What the objects with a number of ours tell of it, each by how much of it is seen.
struct NumberBallot {
    private typealias Votes = (picture: Double, bare: Double)

    /// Of the objects that have no other number to be seen by.
    private var own: Votes = (0, 0)
    /// Of those that it is a mark or a floor of.
    private var further: Votes = (0, 0)
    private var unknown = 0.0

    /// The objects of the number itself go first: a mark that others need not may be all they have.
    var verdict: BallotVerdict {
        let votes = own.picture + own.bare > 0 ? own : further
        guard TheirLook.isPicture(seen: votes.picture + votes.bare, bare: unknown) else { return .unknown }
        return TheirLook.isPicture(seen: votes.picture, bare: votes.bare) ? .picture : .bare
    }

    mutating func add(_ verdict: BallotVerdict, _ amount: Double, isOwn: Bool) {
        switch (verdict, isOwn) {
        case (.picture, true): own.picture += amount
        case (.picture, false): further.picture += amount
        case (.bare, true): own.bare += amount
        case (.bare, false): further.bare += amount
        case (.unknown, _): unknown += amount
        }
    }
}
