import Testing

@testable import TDJCore

@Test func waveformRangeIndexPreservesEveryPeakAtAllZoomRanges() {
    for count in [0, 1, 2, 3, 4, 5, 7, 8, 11, 12, 13, 31, 47, 48, 49, 128, 257] {
        let bins = (0..<count).map { i in
            WaveformBin(minimum: -Float((i * 17) % 97) / 97, maximum: Float((i * 13) % 89) / 89,
                        rms: Float((i * 23) % 53) / 53)
        }
        let index = WaveformRangeIndex(bins)
        #expect(index.count == count)
        #expect(index.extent(from: count, to: -1) == .init())
        for low in -2...(count + 2) {
            for high in stride(from: low, through: count + 2, by: count <= 49 ? 1 : 7) {
                let values = bins[max(0, min(count, low))..<max(0, min(count, high))]
                let actual = index.extent(from: low, to: high)
                #expect(actual.minimum == values.reduce(Float(0)) { min($0, $1.minimum) })
                #expect(actual.maximum == values.reduce(Float(0)) { max($0, $1.maximum) })
                #expect(actual.rms == values.reduce(Float(0)) { max($0, $1.rms) })
            }
        }
    }
}

@Test func waveformRangeIndexFitsTwoLongMixesInTheCache() {
    let quiet = WaveformBin(minimum: 0, maximum: 0, rms: 0)
    func bytes(_ count: Int) -> Int {
        WaveformRangeIndex(Array(repeating: quiet, count: count)).storageBytes
    }
    #expect(bytes(388_443) + bytes(362_299) <= 16 * 1024 * 1024)
}

@Test func waveformRangeIndexKeepsWindowPositionsAndClampsIndividualBins() {
    let bins = [
        WaveformBin(minimum: -1, maximum: 1, rms: 1),
        WaveformBin(minimum: 0.2, maximum: 0.4, rms: -0.1),
        WaveformBin(minimum: -0.4, maximum: -0.2, rms: 0.3),
        WaveformBin(minimum: -0.7, maximum: 0.6, rms: 0.5),
        WaveformBin(minimum: -0.2, maximum: 0.2, rms: 0.2),
        WaveformBin(minimum: -0.3, maximum: 0.3, rms: 0.1),
        WaveformBin(minimum: -1, maximum: 1, rms: 1),
    ]
    let index = WaveformRangeIndex(window: bins[1..<6])
    #expect(index.count == 5)
    #expect(index.extent(from: 0, to: 1) == .init())
    #expect(index.extent(from: 0, to: 2) == .init(minimum: 0, maximum: 0.4, rms: 0))
    #expect(index.extent(from: 2, to: 3) == .init(minimum: -0.4, maximum: 0, rms: 0.3))
    #expect(index.extent(from: 2, to: 6) == .init(minimum: -0.7, maximum: 0.6, rms: 0.5))
    #expect(index.extent(from: 0, to: bins.count) == .init(minimum: -0.7, maximum: 0.6, rms: 0.5))
    #expect(index.extent(from: 5, to: bins.count) == .init(minimum: -0.3, maximum: 0.3, rms: 0.1))
    #expect(index.storageBytes >= 5 * MemoryLayout<WaveformBin>.stride)
}
