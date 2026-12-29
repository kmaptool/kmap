/// Whether the library has a TYP already.
enum TypHolding: Equatable {
    case none
    /// Other bytes of the same product: another variant or version.
    case family
    /// The same bytes, with the name in the library.
    case exact(String)
}
