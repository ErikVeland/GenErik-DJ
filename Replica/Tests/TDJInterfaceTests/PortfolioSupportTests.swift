import Foundation
import Testing
@testable import TDJInterface

struct PortfolioSupportTests {
    @Test func releasedPortfolioLinksExcludeSelfAndLabelVisionOnlyApp() {
        let expected = [
            "6836347807": "Ultimate Lemmix",
            "6842349614": "Ultimate Lemmix AR (Apple Vision Pro)",
            "6760696150": "PiDay",
            "6844592293": "Solitaire: Felt or Flight",
            "6841451496": "No Vacancy: Room 215",
        ]
        let apps = PortfolioApp.available
        #expect(apps.count == expected.count)
        for app in apps {
            #expect(expected[app.id] == app.title)
            #expect(app.url.absoluteString == "https://apps.apple.com/app/id\(app.id)")
        }
    }

    @Test @MainActor func tipsDoNotCreateFeatureEntitlements() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let expired = Date().addingTimeInterval(-StoreAccess.previewDuration - 60)
        let access = StoreAccess(root: root, now: expired, developerAccess: false)
        #expect(StoreAccess.supportTipProductID == "org.generikdj.replica.support.tip")
        #expect(!StoreAccess.isFeatureProductID(StoreAccess.supportTipProductID))
        #expect(StoreAccess.isFeatureProductID("org.generikdj.replica.controller.lifetime"))
        #expect(StoreAccess.isFeatureProductID("org.generikdj.replica.recording.monthly"))
        for feature in StoreAccessFeature.allCases {
            #expect(!access.hasPurchase(for: feature))
            #expect(!access.isUnlocked(feature))
        }
        #expect(!access.personalisationIsUnlocked)
    }
}
