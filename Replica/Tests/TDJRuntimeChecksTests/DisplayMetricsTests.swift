import Foundation
import TDJRuntimeChecks
import Testing

@Test func displayObservationsSeparateCallbacksFromSnapshotUpdates() throws {
    var observations = AudioCheckDisplayAccumulator()
    for (time, frame) in [(0.0, UInt64(0)), (0.016, 0), (0.032, 512), (0.080, 1024)] {
        observations.observe(timestamp: time, expectedInterval: 0.016, outputFrame: frame)
    }
    let result = observations.summary
    #expect(result.callbacks == 4 && result.observedSnapshotVersions == 3)
    #expect(abs(result.maximumCallbackIntervalMilliseconds - 48) < 0.000001)
    #expect(abs(result.maximumIntervalToExpectedPeriodRatio - 3) < 0.000001)
    #expect(abs(try #require(result.meanSnapshotUpdateIntervalMilliseconds) - 40) < 0.000001)
    #expect(result.scope.contains("do not prove"))
    _ = try JSONEncoder().encode(result)
}

@Test func displayObservationsRejectInvalidTimesAndEncodeAnEmptyCheck() throws {
    var observations = AudioCheckDisplayAccumulator()
    _ = try JSONEncoder().encode(observations.summary)
    observations.observe(timestamp: 10, expectedInterval: 0, outputFrame: nil)
    observations.observe(timestamp: .nan, expectedInterval: 0.016, outputFrame: 0)
    observations.observe(timestamp: 9, expectedInterval: 0.016, outputFrame: 0)
    observations.observe(timestamp: 10, expectedInterval: 0.016, outputFrame: 0)
    observations.observe(timestamp: 11, expectedInterval: .infinity, outputFrame: 1)
    let result = observations.summary
    #expect(result.callbacks == 2 && result.invalidTimestamps == 3)
    #expect(result.observedSnapshotVersions == 1 && result.meanSnapshotUpdateIntervalMilliseconds == nil)
    #expect(result.maximumIntervalToExpectedPeriodRatio == 0)
    _ = try JSONEncoder().encode(result)
}

@Test func displayObservationsRetainLateStallsAfterTheInitialTimelineFills() throws {
    var observations = AudioCheckDisplayAccumulator(nanosecondsPerMachTick: 1)
    for index in 0...128 {
        observations.observe(
            timestamp: Double(index) / 8, expectedInterval: 0.016, outputFrame: UInt64(index) * 6000,
            arrivalMachTicks: UInt64(index) * 125_000_000)
    }
    observations.observe(
        timestamp: 29.23, expectedInterval: 0.016, outputFrame: 1_403_040, arrivalMachTicks: 29_230_000_000)
    observations.observe(
        timestamp: 118.701, expectedInterval: 0.016, outputFrame: 5_697_648, arrivalMachTicks: 118_701_000_000)

    let gaps = observations.summary.gaps
    #expect(gaps.events.map(\.callback) == Array(2...129))
    #expect(gaps.eventsDropped == 2)
    #expect(gaps.longestEventCapacity == 32 && gaps.longestEvents.count == 32)
    let late = Array(gaps.longestEvents.suffix(2))
    #expect(late.map(\.callback) == [130, 131])
    #expect(late.map(\.previousArrivalMachTicks) == [16_000_000_000, 29_230_000_000])
    #expect(late.map(\.arrivalMachTicks) == [29_230_000_000, 118_701_000_000])
    #expect(late.map(\.previousOutputFrame) == [768_000, 1_403_040])
    #expect(late.map(\.outputFrame) == [1_403_040, 5_697_648])
    #expect(late.map(\.arrivalIntervalMilliseconds) == [13_230, 89_471])
    let json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(gaps)) as? [String: Any])
    let timeline = try #require(json["longestEvents"] as? [[String: Any]])
    #expect(timeline.suffix(2).compactMap { $0["callback"] as? Int } == [130, 131])
}

@Test(arguments: [0, 2]) func longestDisplayGapRetentionUsesEitherClockAndHonoursCapacity(capacity: Int) {
    var observations = AudioCheckDisplayAccumulator(gapCapacity: capacity, nanosecondsPerMachTick: 1)
    let events: [(Double, UInt64?)] = [(0, 0), (0.0625, 62_500_000), (0.1875, 187_500_000),
                                       (0.203125, 1_187_500_000), (0.453125, nil)]
    for (timestamp, arrival) in events {
        observations.observe(timestamp: timestamp, expectedInterval: 0.016, outputFrame: nil, arrivalMachTicks: arrival)
    }

    let gaps = observations.summary.gaps
    #expect(gaps.capacity == capacity && gaps.longestEventCapacity == capacity)
    #expect(gaps.eventsDropped == 4 - capacity)
    if capacity == 0 {
        #expect(gaps.events.isEmpty && gaps.longestEvents.isEmpty)
    } else {
        #expect(gaps.events.map(\.callback) == [2, 3])
        #expect(gaps.longestEvents.map(\.callback) == [4, 5])
        #expect(gaps.longestEvents.map(\.displayIntervalMilliseconds) == [15.625, 250])
        #expect(gaps.longestEvents.map(\.arrivalIntervalMilliseconds) == [1000, nil])
    }
}
