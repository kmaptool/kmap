/// A lock file that does not open.
struct LockFileClosed: Error {
    /// For lack of rights, as the file of another user.
    let isRefused: Bool
}
