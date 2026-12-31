enum PixelChange {
    case none
    /// With a message, if any.
    case made(String? = nil)
    /// Nothing was changed, without an error.
    case note(String)
    case refused(String)

    var isMade: Bool { if case .made = self { true } else { false } }
}
