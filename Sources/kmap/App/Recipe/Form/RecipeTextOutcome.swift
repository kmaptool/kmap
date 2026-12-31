enum RecipeTextOutcome {
    /// With the reason, if a part of the text was refused.
    case typing(refusal: String?)
    case accepted
    case cancelled
}
