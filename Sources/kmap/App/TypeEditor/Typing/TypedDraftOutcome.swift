enum TypedDraftOutcome {
    case typing
    /// By Enter. The text stays until `clear`.
    case accepted
    case cancelled
    case quit
}
