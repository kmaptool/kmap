import Foundation

/// A limit in seconds fails on a busy machine. The growth does not depend on the speed.
enum TimeGrowth {
    /// Between the 4 of linear work and the 16 of quadratic work.
    static let mostOfLinear = 8.0

    private static let leastRounds = 3
    /// Other work on the machine only adds time, so more rounds come closer to the true one.
    private static let mostRounds = 10

    /// How many times longer `work` takes on 4 times the size, by the shortest runs.
    static func over4Times<Input>(
        _ size: Int,
        prepare: (Int) -> Input,
        work: (Input) -> Void
    ) -> Double {
        func time(_ size: Int) -> Double {
            let input = prepare(size)
            let started = now()
            work(input)
            return max(1, now() - started)
        }
        var short = Double.infinity, long = Double.infinity
        for round in 1...mostRounds {
            short = min(short, time(size))
            long = min(long, time(4 * size))
            if round >= leastRounds, long / short < mostOfLinear { break }
        }
        return long / short
    }

    #if !os(Windows)
    /// The processor time of this thread, which the waits for a core are not in. On WSL1 it has a
    /// step of 15 ms, too long for a short run.
    private static let clock: clockid_t = {
        var step = timespec()
        clock_getres(CLOCK_THREAD_CPUTIME_ID, &step)
        return step.tv_sec == 0 && step.tv_nsec < 10_000 ? CLOCK_THREAD_CPUTIME_ID : CLOCK_MONOTONIC
    }()
    #endif

    /// In nanoseconds.
    private static func now() -> Double {
        #if os(Windows)
        // The thread times there have a step of 15 ms too.
        return Double(DispatchTime.now().uptimeNanoseconds)
        #else
        var time = timespec()
        clock_gettime(clock, &time)
        return Double(time.tv_sec) * 1e9 + Double(time.tv_nsec)
        #endif
    }
}
