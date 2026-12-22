import Foundation

/// Exact min/max range queries avoid rescanning a whole track when drawing its overview.
public struct WaveformRangeIndex: Sendable {
    public struct Extent: Sendable, Equatable {
        public var minimum: Float = 0
        public var maximum: Float = 0
        /// Loudest RMS in the range. Drawn as the body inside the peak outline.
        public var rms: Float = 0
        public init(minimum: Float = 0, maximum: Float = 0, rms: Float = 0) {
            self.minimum = minimum
            self.maximum = maximum
            self.rms = rms
        }
        mutating func include(_ other: Extent) {
            minimum = min(minimum, other.minimum)
            maximum = max(maximum, other.maximum)
            rms = max(rms, other.rms)
        }
    }
    public let count: Int
    let startIndex: Int
    var endIndex: Int { startIndex + count }
    private let nodes: [Extent]
    private let groups: Int
    public var storageBytes: Int { nodes.count * MemoryLayout<Extent>.stride }

    public init(_ bins: [WaveformBin]) {
        self.init(window: bins[...])
    }

    package init(window bins: ArraySlice<WaveformBin>) {
        count = bins.count
        startIndex = bins.startIndex
        // Store the exact bins after a binary tree of four-bin groups.
        let size = (bins.count + 3) / 4
        groups = size
        let start = 2 * size
        var tree = [Extent](repeating: Extent(), count: start + size * 4)
        for (i, bin) in bins.enumerated() {
            tree[start + i] = Extent(
                minimum: min(0, bin.minimum), maximum: max(0, bin.maximum), rms: max(0, bin.rms))
        }
        for i in 0..<size {
            let child = start + 4 * i
            var group = tree[child]
            group.include(tree[child + 1])
            group.include(tree[child + 2])
            group.include(tree[child + 3])
            tree[size + i] = group
        }
        for i in stride(from: size - 1, through: 1, by: -1) {
            tree[i] = tree[i * 2]
            tree[i].include(tree[i * 2 + 1])
        }
        nodes = tree
    }
    public func extent(from lower: Int, to upper: Int) -> Extent {
        var low = max(startIndex, min(endIndex, lower)) - startIndex
        var high = max(startIndex, min(endIndex, upper)) - startIndex
        let start = 2 * groups
        if high == low + 1 { return nodes[start + low] }
        var result = Extent()
        // Only complete groups can use the tree.
        while low < high && low % 4 != 0 {
            result.include(nodes[start + low])
            low += 1
        }
        while low < high && high % 4 != 0 {
            high -= 1
            result.include(nodes[start + high])
        }
        low = groups + low / 4
        high = groups + high / 4
        while low < high {
            if low % 2 == 1 {
                result.include(nodes[low])
                low += 1
            }
            if high % 2 == 1 {
                high -= 1
                result.include(nodes[high])
            }
            low /= 2
            high /= 2
        }
        return result
    }
}
