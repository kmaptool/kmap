enum FilePickerWanted: Equatable {
    /// Any file for no extensions.
    case file(extensions: [String])
    case directory
}
