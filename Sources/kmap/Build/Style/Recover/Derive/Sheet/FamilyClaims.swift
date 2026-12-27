/// What draws a family rule, as `shop=*`.
struct FamilyClaims {
    var whole: [Int: CodeClaim]
    var own: [(kinds: [String], claims: [Int: CodeClaim])] = []
}
