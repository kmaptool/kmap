enum PixelEditorPrompt {
    case addColour
    case changeColour(index: Int)
    case size
    /// Before unsaved changes are lost, by closing the screen or by ^C.
    case confirmDiscard(quitting: Bool)

    var isColour: Bool {
        switch self {
        case .addColour, .changeColour: true
        case .size, .confirmDiscard: false
        }
    }
}
