/// A multipolygon with a description.
struct DescribedMultipolygon {
    let id: Int64
    let text: PlaceText
    let members: MultipolygonMembers
}
