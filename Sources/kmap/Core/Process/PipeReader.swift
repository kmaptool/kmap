/// Reads as the child prints: a full pipe would stop it.
#if os(Windows)
typealias PipeReader = WindowsPipeReader
#else
typealias PipeReader = POSIXPipeReader
#endif
