/// A receiver of the log. Called from any thread, 1 event at a time. Must not write to the same
/// log.
protocol LogSink: AnyObject {
    func receive(_ event: LogEvent)
}
