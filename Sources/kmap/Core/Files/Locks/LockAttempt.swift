enum LockAttempt {
    case locked
    case busy
    /// The system cannot lock the file.
    case failed
}
