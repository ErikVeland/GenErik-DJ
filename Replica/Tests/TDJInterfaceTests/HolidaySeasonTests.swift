import Foundation
import Testing
@testable import TDJInterface

struct HolidaySeasonTests {
    private let utc = TimeZone(secondsFromGMT: 0)!

    @Test func onlyHolidayDatesAreIncluded() throws {
        let formatter = ISO8601DateFormatter()
        let cases: [(String, HolidaySeason?)] = [
            ("2026-12-23T23:59:59Z", nil),
            ("2026-12-24T00:00:00Z", .christmas),
            ("2026-12-25T12:00:00Z", .christmas),
            ("2026-12-26T23:59:59Z", .christmas),
            ("2026-12-27T00:00:00Z", nil),
            ("2026-12-30T23:59:59Z", nil),
            ("2026-12-31T00:00:00Z", .newYear),
            ("2027-01-01T23:59:59Z", .newYear),
            ("2027-01-02T00:00:00Z", nil),
            ("2027-07-25T12:00:00Z", nil),
        ]
        for (timestamp, expected) in cases {
            let date = try #require(formatter.date(from: timestamp))
            #expect(HolidaySeason.current(on: date, timeZone: utc) == expected)
        }
    }

    @Test func datesUseDeviceTimeZoneInsteadOfUTC() throws {
        let formatter = ISO8601DateFormatter()
        let brisbane = try #require(TimeZone(identifier: "Australia/Brisbane"))
        let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let christmasBoundary = try #require(formatter.date(from: "2026-12-23T14:00:00Z"))
        #expect(HolidaySeason.current(on: christmasBoundary, timeZone: brisbane) == .christmas)
        #expect(HolidaySeason.current(on: christmasBoundary, timeZone: losAngeles) == nil)
        let januaryBoundary = try #require(formatter.date(from: "2027-01-01T14:00:00Z"))
        #expect(HolidaySeason.current(on: januaryBoundary, timeZone: brisbane) == nil)
        #expect(HolidaySeason.current(on: januaryBoundary, timeZone: losAngeles) == .newYear)
    }
}
