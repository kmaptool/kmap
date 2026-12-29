import Foundation

struct OutputPlacement: BuildStep {
    /// Where `moved`, the partial is the only copy.
    private typealias Staged = (source: URL, partial: URL, moved: Bool)

    let context: BuildContext
    var unfinished = UnfinishedFiles.shared
    var isSameDisk: @Sendable (URL, URL) -> Bool = { Volume.same($0, $1) }

    /// All or none, or a receiver shows parts of 2 maps.
    func place(_ outputs: [(source: URL, destination: URL)]) throws -> [BuildOutput] {
        var staged: [Staged] = []
        do {
            for output in outputs { staged.append(try stage(output.source, for: output.destination)) }
            if control.stopAsked() { throw CancellationError() }
            for item in staged where !item.moved {
                guard unfinished.forget(item.partial) else { throw CancellationError() }
            }
            // A BaseCamp folder held open stays whole.
            try FileReplacement.replace(zip(outputs, staged).map { ($0.destination, $1.partial) })
        } catch {
            for item in staged { unstage(item) }
            throw error
        }
        for item in staged where !item.moved { FileTools.removeIfPresent(item.source) }
        return outputs.map { output in
            let destination = output.destination
            let size = Folders.size(of: destination)
            log.ok("→ \(PathText.display(destination))  \(Fmt.bytes(size))")
            return BuildOutput(name: destination.lastPathComponent, url: destination, size: size)
        }
    }

    private func stage(_ source: URL, for destination: URL) throws -> Staged {
        let folder = destination.deletingLastPathComponent()
        if isSameDisk(source, folder) {
            // Not a name that is swept: it may stay the only copy.
            let moved = destination.appendingPathExtension("\(UUID().uuidString.prefix(8)).partial")
            // Never a copy: 2 mounts of 1 disk look like 1 volume.
            if (try? FileTools.rename(source, to: moved)) != nil { return (source, moved, true) }
        }
        let partial = SideNames.copy(of: destination)
        // To another disk it takes a while, and is of no use unfinished.
        guard unfinished.add(partial) else { throw CancellationError() }
        do {
            try StoppableCopy.copy(source, to: partial, shouldStop: control.stopAsked)
        } catch {
            unstage((source, partial, false))
            throw error
        }
        return (source, partial, false)
    }

    private func unstage(_ item: Staged) {
        guard item.moved else {
            FileTools.removeIfPresent(item.partial)
            unfinished.forget(item.partial)
            return
        }
        if (try? FileTools.move(item.partial, to: item.source)) == nil, FileTools.exists(item.partial) {
            log.warn("the new map stays in \(PathText.display(item.partial))")
        }
    }
}
