import Foundation
import StoreKit
import SwiftUI

struct PortfolioApp: Identifiable, Sendable {
    let id: String
    let title: String

    var url: URL { URL(string: "https://apps.apple.com/app/id\(id)")! }

    static let available: [Self] = [
        .init(id: "6836347807", title: "Ultimate Lemmix"),
        .init(id: "6842349614", title: "Ultimate Lemmix AR (Apple Vision Pro)"),
        .init(id: "6760696150", title: "PiDay"),
        .init(id: "6844592293", title: "Solitaire: Felt or Flight"),
        .init(id: "6841451496", title: "No Vacancy: Room 215"),
    ]
}

struct MoreAppsSettings: View {
    var body: some View {
        SettingsGroup("More Apps") {
            ForEach(PortfolioApp.available) { app in
                Link(destination: app.url) {
                    HStack {
                        Text(app.title)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.right")
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityHint("Opens the App Store")
            }
        }
    }
}

/// Shown only in Help & About and Support, away from the mixing workspace.
struct SeasonalGreeting: View {
    var body: some View {
        if let season = HolidaySeason.current() {
            HStack(spacing: 8) {
                Image(systemName: season.symbol)
                    .accessibilityHidden(true)
                Text(season.greeting)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
    }
}

struct SupportSettings: View {
    let access: StoreAccess

    var body: some View {
        SeasonalGreeting()
        SettingsGroup("Support GenErik DJ") {
            Text("If you enjoy GenErik DJ, you can leave an optional tip. Tips are repeatable and do not unlock any features.")
                .font(.subheadline)
                .lineLimit(nil)
            if access.developerAccess {
                Text("Support purchases are unavailable in developer builds.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if let product = access.supportTipProduct {
                Button {
                    Task { await access.purchaseSupportTip() }
                } label: {
                    HStack {
                        Text("Leave a tip")
                        Spacer(minLength: 8)
                        Text(product.displayPrice).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .disabled(access.supportTipPurchasing)
                .accessibilityHint("Makes a one-time optional purchase")
                if access.supportTipPurchasing {
                    ProgressView("Completing purchase…")
                }
            } else if access.supportTipLoading {
                ProgressView("Loading support option…")
            } else {
                Text("Support purchase unavailable.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Try again") {
                    Task { await access.loadSupportTip() }
                }
            }
            if !access.supportTipMessage.isEmpty {
                Text(access.supportTipMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .task { await access.loadSupportTip() }
        MoreAppsSettings()
    }
}
