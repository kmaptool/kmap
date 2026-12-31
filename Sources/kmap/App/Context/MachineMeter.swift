import Foundation

/// The load of the machine, read every 10 frames.
@MainActor
final class MachineMeter {
    private static let framesBetween = 10

    private(set) var load = MachineLoad(cpu: nil, usedMemory: 0, totalMemory: 0)
    private var ticks: CPUTicks?
    private var lastFrame: Int?

    func refresh(at frame: Int) {
        if let lastFrame, frame - lastFrame < Self.framesBetween { return }
        lastFrame = frame
        let (sample, ticks) = MachineLoad.read(since: ticks)
        self.ticks = ticks
        // Without a rate the previous CPU figure stays.
        load = MachineLoad(
            cpu: sample.cpu ?? load.cpu,
            usedMemory: sample.usedMemory,
            totalMemory: sample.totalMemory
        )
    }
}
