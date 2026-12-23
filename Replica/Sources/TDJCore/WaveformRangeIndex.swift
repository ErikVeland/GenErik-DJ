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

        mutating func include(_ bin: WaveformBin) {
            minimum = min(minimum, bin.minimum)
            maximum = max(maximum, bin.maximum)
            rms = max(rms, bin.rms)
        }
    }
    public var count: Int { bins.count }
    let startIndex: Int
    var endIndex: Int { startIndex + count }
    package let bins: [WaveformBin]
    private let nodes: [Extent]
    private let groups: Int

    /// Charges the retained bins even when the track shares their storage.
    public var storageBytes: Int {
        Self.storageBytes(forBinCount: count)
    }

    package static func storageBytes(forBinCount count: Int) -> Int {
        count * MemoryLayout<WaveformBin>.stride + 2 * groupCount(for: count) * MemoryLayout<Extent>.stride
    }

    public init(_ bins: [WaveformBin]) {
        self.init(bins, startIndex: 0)
    }

    package init(window bins: ArraySlice<WaveformBin>) {
        self.init(Array(bins), startIndex: bins.startIndex)
    }

    private init(_ bins: [WaveformBin], startIndex: Int) {
        self.bins = bins
        self.startIndex = startIndex
        let size = Self.groupCount(for: bins.count)
        groups = size
        var tree = [Extent](repeating: Extent(), count: 2 * size)
        for i in 0..<size {
            let start = 4 * i
            var group = Extent()
            for bin in bins[start..<min(start + 4, bins.count)] { group.include(bin) }
            tree[size + i] = group
        }
        for i in stride(from: size - 1, through: 1, by: -1) {
            tree[i] = tree[i * 2]
            tree[i].include(tree[i * 2 + 1])
        }
        nodes = tree
    }

    private static func groupCount(for count: Int) -> Int { (count + 3) / 4 }

    public func extent(from lower: Int, to upper: Int) -> Extent {
        var low = max(startIndex, min(endIndex, lower)) - startIndex
        var high = max(startIndex, min(endIndex, upper)) - startIndex
        var result = Extent()
        if high == low + 1 {
            result.include(bins[low])
            return result
        }
        // Only complete groups can use the tree.
        while low < high && low % 4 != 0 {
            result.include(bins[low])
            low += 1
        }
        while low < high && high % 4 != 0 {
            high -= 1
            result.include(bins[high])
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
