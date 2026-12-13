enum CLIExit {
    static let failed: Int32 = 1
    /// Nothing was attempted.
    static let refused: Int32 = 2
    /// As a shell reports Ctrl+C.
    static let cancelled: Int32 = 130
}
