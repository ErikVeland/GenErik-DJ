import Foundation
import Testing

@testable import TDJInterface

@Test @MainActor func developerAccessSurvivesExpiredPreviewAndLongPerformance() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let now = Date()
    let access = StoreAccess(root: root, now: now.addingTimeInterval(-30 * 86_400), developerAccess: true)
    let start = now.addingTimeInterval(-6 * 3600)
    access.beginPerformance(controllerInput: true, now: start)
    access.beginRecording(now: start)
    access.beginPerformance(now: now)
    #expect(!access.previewIsActive)
    for feature in StoreAccessFeature.allCases {
        #expect(access.isUnlocked(feature))
        #expect(!access.hasPurchase(for: feature))
    }
    #expect(access.personalisationIsUnlocked)
    #expect(!access.controllerLimitReached)
    #expect(!access.recordingLimitReached)
    #expect(access.hasActivePerformance)
    access.endPerformance()
}

@Test @MainActor func developerAccessDoesNotPersistIntoStoreBuild() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let now = Date()
    let developer = StoreAccess(root: root, now: now.addingTimeInterval(-30 * 86_400), developerAccess: true)
    let start = now.addingTimeInterval(-6 * 3600)
    developer.beginPerformance(controllerInput: true, now: start)
    developer.beginRecording(now: start)
    let store = StoreAccess(root: root, developerAccess: false)
    store.beginPerformance(now: now)
    for feature in StoreAccessFeature.allCases { #expect(!store.isUnlocked(feature)) }
    #expect(!store.personalisationIsUnlocked)
    #expect(store.controllerLimitReached)
    #expect(store.recordingLimitReached)
    #expect(store.hasActivePerformance)
    store.endPerformance()
    developer.endPerformance()
}

@Test @MainActor func developerAccessLeavesStorePreviewAvailable() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let access = StoreAccess(root: root, developerAccess: false)
    for feature in StoreAccessFeature.allCases { #expect(access.isUnlocked(feature)) }
    #expect(access.personalisationIsUnlocked)
}

@Test @MainActor func freeFeatureLimitsStartSeparatelyAndSurviveRelaunch() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let start = Date().addingTimeInterval(-3600)
    let access = StoreAccess(root: root, now: start.addingTimeInterval(-30 * 86_400), developerAccess: false)
    access.beginPerformance(controllerInput: true, now: start)
    access.beginRecording(now: start.addingTimeInterval(300))
    access.beginPerformance(now: start.addingTimeInterval(2999))
    #expect(!access.controllerLimitReached)
    #expect(!access.recordingLimitReached)

    let reopened = StoreAccess(root: root, now: start.addingTimeInterval(3000), developerAccess: false)
    reopened.beginPerformance(now: start.addingTimeInterval(3000))
    #expect(reopened.controllerLimitReached)
    #expect(reopened.recordingRemaining == 300)
    #expect(!reopened.recordingLimitReached)
    reopened.beginPerformance(now: start.addingTimeInterval(3300))
    #expect(reopened.recordingLimitReached)
    #expect(reopened.hasActivePerformance)

    reopened.endPerformance()
    #expect(reopened.controllerRemaining == 3000)
    #expect(reopened.recordingRemaining == 3000)
    access.endPerformance()
}

@Test @MainActor func previewTimeDoesNotConsumeFreeFeatureLimits() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let previewEnd = Date().addingTimeInterval(-3600)
    let access = StoreAccess(
        root: root, now: previewEnd.addingTimeInterval(-StoreAccess.previewDuration), developerAccess: false)
    let start = previewEnd.addingTimeInterval(-7200)
    access.beginPerformance(controllerInput: true, now: start)
    access.beginRecording(now: start)
    access.beginPerformance(now: previewEnd)
    #expect(access.controllerRemaining == 3000)
    #expect(access.recordingRemaining == 3000)
    #expect(access.freeRecordingDeadline == previewEnd.addingTimeInterval(3000))
    #expect(!access.controllerLimitReached)
    #expect(!access.recordingLimitReached)
    access.beginPerformance(now: previewEnd.addingTimeInterval(3000))
    #expect(access.controllerLimitReached)
    #expect(access.recordingLimitReached)
    access.endPerformance()
}
