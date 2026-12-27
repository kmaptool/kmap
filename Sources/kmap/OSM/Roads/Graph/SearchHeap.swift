import Foundation

/// The nodes a route search has to visit, the nearest first. A binary heap in 2 flat arrays, with
/// no allocation for an entry.
struct SearchHeap {
    private var distance: [Double] = []
    private var node: [Int32] = []

    mutating func push(_ d: Double, _ n: Int32) {
        distance.append(d)
        node.append(n)
        var child = distance.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            if distance[parent] <= distance[child] { break }
            distance.swapAt(parent, child)
            node.swapAt(parent, child)
            child = parent
        }
    }

    mutating func pop() -> (Double, Int32)? {
        guard !distance.isEmpty else { return nil }
        let top = (distance[0], node[0])
        distance[0] = distance[distance.count - 1]
        node[0] = node[node.count - 1]
        distance.removeLast()
        node.removeLast()
        var parent = 0
        while true {
            let left = parent * 2 + 1, right = left + 1
            var smallest = parent
            if left < distance.count && distance[left] < distance[smallest] { smallest = left }
            if right < distance.count && distance[right] < distance[smallest] { smallest = right }
            if smallest == parent { break }
            distance.swapAt(parent, smallest)
            node.swapAt(parent, smallest)
            parent = smallest
        }
        return top
    }
}
