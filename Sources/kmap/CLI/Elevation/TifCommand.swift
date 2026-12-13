import Foundation

struct TifCommand: CLICommand {
    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["dump"])
        if let refused = flags.refusal("tif", positionals: 1) { return refused }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse("usage: kmap tif <file.tif> [--dump <out.f32>]")
        }
        let source = URL(fileURLWithPath: path), dump = flags.value("dump").map { URL(fileURLWithPath: $0) }
        if let refusal = OverwriteCheck.refusal("tif", writing: [dump], reading: [source]) {
            return CLIOutput.refuse(refusal)
        }
        guard FileTools.exists(source) else { return CLIOutput.failure("file not found: \(path)") }
        do {
            let started = Date()
            let tiff = try GeoTIFF(contentsOf: source)
            CLILog.line("\(tiff.width)×\(tiff.height)")
            CLILog.line(String(format: "sample (0,0) at %.9f, %.9f", tiff.originLon, tiff.originLat))
            CLILog.line(String(format: "step %.12f lon, %.12f lat", tiff.stepLon, tiff.stepLat))
            if let dump {
                let written = try dumpSamples(of: tiff, to: dump)
                CLILog.line("wrote \(written) bytes")
            }
            let seconds = Date().timeIntervalSince(started)
            CLILog.line(String(format: "read in %.1f s", seconds))
            CLIOutput.result([
                "width": .int(tiff.width), "height": .int(tiff.height),
                "originLon": .double(tiff.originLon),
                "originLat": .double(tiff.originLat),
                "stepLon": .double(tiff.stepLon),
                "stepLat": .double(tiff.stepLat),
                "seconds": .double(seconds)
            ])
            return 0
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }

    private func dumpSamples(of tiff: GeoTIFF, to url: URL) throws -> Int {
        // Damage is found midway: the file is opened only once all is read.
        var samples = Data()
        for row in 0..<tiff.height {
            for value in try tiff.row(row) {
                withUnsafeBytes(of: value.bitPattern.littleEndian) { samples.append(contentsOf: $0) }
            }
        }
        guard FileTools.exists(url) else {
            try FileTools.write(samples, to: url)
            return samples.count
        }
        let file = FileTools.resolvingLinks(url)
        // In place: a device or a pipe, which cannot be emptied first, and a file in a folder that takes
        // no other, as `/dev/stdout` sent to a file.
        if FileTools.type(of: file) != .typeRegular {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.write(contentsOf: samples)
        } else if FileManager.default.isWritableFile(atPath: file.deletingLastPathComponent().path) {
            try FileTools.write(samples, to: file)
        } else {
            let handle = try FileTools.openForWriting(file, appending: false)
            defer { try? handle.close() }
            try handle.write(contentsOf: samples)
        }
        return samples.count
    }
}
