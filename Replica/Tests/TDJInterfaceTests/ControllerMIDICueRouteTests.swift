import Testing
import TDJCore
@testable import TDJInterface

struct ControllerMIDICueRouteTests {
    private func binding(_ action: ControllerAction, number: UInt8 = 12, channel: UInt8 = 0,
                         shifted: Bool = false) -> ControllerBinding {
        .init(source: 91, group: 0, channel: channel, kind: .note, number: number,
              parameter: nil, noteNumber: nil, action: action, encoding: .absolute,
              inverted: false, shifted: shifted)
    }

    private func note(_ number: UInt8, off: Bool = false, velocity: Int = 64,
                      maximum: Int = 127, channel: UInt8 = 0) -> ControllerMIDIMessage {
        .init(kind: .note, channel: channel, number: number, value: off ? 0 : velocity,
              maximum: maximum, isNoteOff: off)
    }

    @Test func routesOrderedPressesAndConsumesHeldAndReleaseEdges() throws {
        var route = try #require(ControllerMIDICueRoute(bindings: [
            binding(.cueA), binding(.cueB, number: 13)
        ]))
        var commands: [DeckID] = []
        let receipts = route.consume([
            note(12), note(12), note(13), note(12, off: true), note(12),
            note(99), note(13, off: true)
        ]) { commands.append($0) }
        #expect(commands == [.a, .b, .a])
        #expect(receipts == [0: .a, 1: .a, 2: .b, 3: .a, 4: .a, 6: .b])
        let next = route.consume([note(13), note(12)]) { commands.append($0) }
        #expect(commands == [.a, .b, .a, .b])
        #expect(next == [0: .b, 1: .a])
    }

    @Test func noteOnZeroInMIDI2IsAnEdgeButMIDI1ReleaseIsNot() throws {
        var route = try #require(ControllerMIDICueRoute(bindings: [binding(.cueA)]))
        var commands: [DeckID] = []
        let receipts = route.consume([
            note(12, off: true), note(12, velocity: 0, maximum: 65535),
            note(12, velocity: 0, maximum: 65535)
        ]) { commands.append($0) }
        #expect(commands == [.a])
        #expect(receipts == [0: .a, 1: .a, 2: .a])
    }

    @Test func rejectsMixedShiftedAndOverlappingRoutes() {
        #expect(ControllerMIDICueRoute(bindings: []) == nil)
        #expect(ControllerMIDICueRoute(bindings: [binding(.cueA), binding(.playB, number: 13)]) == nil)
        #expect(ControllerMIDICueRoute(bindings: [binding(.cueA, shifted: true)]) == nil)
        #expect(ControllerMIDICueRoute(bindings: [binding(.cueA), binding(.cueB)]) == nil)
        #expect(ControllerMIDICueRoute(bindings: [binding(.cueStateA)]) == nil)
    }

    @Test func rejectsOncePerPhysicalPressAndNeverReplaysOnTheUI() throws {
        enum Failure: Error { case notAccepted }
        var route = try #require(ControllerMIDICueRoute(bindings: [
            binding(.cueA), binding(.cueB, number: 13)
        ]))
        var attempts: [DeckID] = []
        let receipts = route.consume([
            note(12), note(13), note(13), note(12, off: true), note(12)
        ]) { deck in
            attempts.append(deck)
            if deck == .b { throw Failure.notAccepted }
        }
        #expect(receipts == [0: .a, 1: .b, 2: .b, 3: .a, 4: .a])
        #expect(attempts == [.a, .b, .a])
        let next = route.consume([note(13), note(13, off: true), note(13)]) { attempts.append($0) }
        #expect(next == [0: .b, 1: .b, 2: .b])
        #expect(attempts == [.a, .b, .a, .b])
    }

    @Test func inboxKeepsReceiptsBoundToTheOriginalDecodedFrame() throws {
        let route = try #require(ControllerMIDICueRoute(bindings: [binding(.cueA)]))
        let inbox = ControllerMIDIInbox()
        inbox.installCueRoute(source: 100, route: route) { _ in }
        inbox.append(source: 20, messages: [note(12)])
        inbox.append(source: 100, messages: [note(12), note(12, off: true)])
        inbox.invalidateCueRoute()
        inbox.append(source: 100, messages: [note(12)])
        let (frames, overflow, _) = inbox.take()
        #expect(!overflow)
        #expect(frames.count == 3)
        #expect(frames[0].cueReceipts.isEmpty)
        #expect(frames[1].cueReceipts == [0: .a, 1: .a])
        #expect(frames[2].cueReceipts.isEmpty)
    }
}
