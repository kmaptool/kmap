import Foundation

/// Memory aligned to a cache line, for trivial types only. An array would share its reference count
/// between the threads that read it.
struct GrowingMemory<Number>: ~Copyable {
    /// In bytes. Longer lines are multiples of it.
    static var line: Int { 64 }

    private(set) var start: UnsafeMutablePointer<Number>
    private(set) var count = 0
    private var capacity: Int
    /// With room to align `start`.
    private var allocated: UnsafeMutableRawPointer

    init(capacity: Int = 1) {
        self.capacity = max(1, capacity)
        allocated = Self.resized(nil, to: self.capacity)
        start = Self.start(in: allocated)
    }

    deinit { free(allocated) }

    mutating func append(_ number: Number) {
        take(atMost: 1) {
            $0.pointee = number
            return 1
        }
    }

    /// `body` returns how many numbers are written.
    mutating func take(atMost more: Int, _ body: (UnsafeMutablePointer<Number>) -> Int) {
        if capacity - count < more { resize(to: max(capacity * 2, count + more)) }
        count += body(start + count)
    }

    /// Releases the unused memory.
    mutating func trim() { resize(to: max(1, count)) }

    private mutating func resize(to capacity: Int) {
        let shift = UnsafeMutableRawPointer(start) - allocated
        allocated = Self.resized(allocated, to: capacity)
        start = Self.start(in: allocated)
        // Seldom, as large blocks keep their offset in a page.
        if UnsafeMutableRawPointer(start) - allocated != shift {
            memmove(start, allocated + shift, count * MemoryLayout<Number>.stride)
        }
        self.capacity = capacity
    }

    private static func start(in allocated: UnsafeMutableRawPointer) -> UnsafeMutablePointer<Number> {
        allocated.alignedUp(toMultipleOf: line).assumingMemoryBound(to: Number.self)
    }

    private static func resized(_ old: UnsafeMutableRawPointer?, to capacity: Int) -> UnsafeMutableRawPointer {
        guard let new = realloc(old, capacity * MemoryLayout<Number>.stride + line) else {
            fatalError("no memory for \(capacity) numbers")
        }
        return new
    }
}
