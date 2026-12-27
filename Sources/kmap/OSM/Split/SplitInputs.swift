import Foundation

struct SplitInputs {
    let urls: [URL]
    /// A task's cancellation is not seen on the threads of the readers.
    private let shouldStop: () -> Bool
    private let course: ProgressCourse<Int>

    init(_ urls: [URL], shouldStop: @escaping () -> Bool = { false }) {
        self.urls = urls
        self.shouldStop = shouldStop
        course = ProgressCourse(weights: urls.map { Double(FileTools.size(of: $0)) })
    }

    var count: Int { urls.count }
    var indices: Range<Int> { urls.indices }
    /// Which copy of a repeated object counts. With several inputs it is the first, the only 1 written.
    /// With 1 it is the last, as mkgmap takes it.
    var lastStands: Bool { urls.count == 1 }

    func reader(_ index: Int, reporting report: ProgressReport = .silent) -> PBFReader {
        var reader = PBFReader(url: urls[index], shouldStop: shouldStop)
        reader.progress = report.part(index, of: course)
        return reader
    }

    func stopIfAsked() throws {
        if shouldStop() { throw CancellationError() }
    }
}
