enum RecoverGroundAnswer {
    case download([(region: Region, size: Int64?)])
    /// No more regions to download: the cached data must do.
    case takeAny
    case none(reason: String)
}
