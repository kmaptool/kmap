import Foundation

/// Work spread across the cores, the results in order.
enum Lanes {
    static func map<T>(_ count: Int, lanes: Int = Machine.cores, _ item: @Sendable (Int) -> T) -> [T] {
        guard count > 0 else { return [] }
        let span = (count + max(1, min(lanes, count)) - 1) / max(1, min(lanes, count))
        // With the count not a multiple of the span, the last lanes asked for would start past the
        // end.
        let lanes = (count + span - 1) / span
        return [T](unsafeUninitializedCapacity: count) { buffer, initialized in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: lanes) { lane in
                for at in (lane * span)..<min(count, (lane + 1) * span) {
                    (out.baseAddress! + at).initialize(to: item(at))
                }
            }
            initialized = count
        }
    }

    /// `scratch` is made once per lane.
    static func map<T, Scratch>(
        _ count: Int,
        lanes: Int = Machine.cores,
        scratch: @Sendable () -> Scratch,
        _ item: @Sendable (inout Scratch, Int) -> T
    ) -> [T] {
        guard count > 0 else { return [] }
        let span = (count + max(1, min(lanes, count)) - 1) / max(1, min(lanes, count))
        let lanes = (count + span - 1) / span
        return [T](unsafeUninitializedCapacity: count) { buffer, initialized in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: lanes) { lane in
                var held = scratch()
                for at in (lane * span)..<min(count, (lane + 1) * span) {
                    (out.baseAddress! + at).initialize(to: item(&held, at))
                }
            }
            initialized = count
        }
    }

    /// Throws the failure of the lowest index. `failures` is all nil, before and after.
    static func each(_ count: Int, failures: inout [Error?], _ body: (Int) throws -> Void) throws {
        guard count > 0 else { return }
        withoutActuallyEscaping(body) { body in
            failures.withUnsafeMutableBufferPointer { errors in
                // `body` is to share nothing between 2 indices.
                nonisolated(unsafe) let errors = errors
                nonisolated(unsafe) let body = body
                DispatchQueue.concurrentPerform(iterations: count) { i in
                    do { try body(i) } catch { errors[i] = error }
                }
            }
        }
        guard let failure = failures[..<count].lazy.compactMap({ $0 }).first else { return }
        for i in 0..<count { failures[i] = nil }
        throw failure
    }
}
