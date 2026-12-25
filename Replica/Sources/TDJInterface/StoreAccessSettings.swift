import StoreKit
import SwiftUI
import UniformTypeIdentifiers

struct StoreAccessSettings: View {
    @Bindable var model: ReplicaModel
    @AppStorage(StoreAccess.customDJNameKey) private var customDJName = ""
    @State private var importingLogo = false
    @State private var personalisationMessage = ""
    private var access: StoreAccess { model.storeAccess }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if access.developerAccess {
                SettingsGroup("Developer access") {
                    Text("All features are unlocked without purchases or time limits.").lineLimit(nil)
                }
            } else {
                SettingsGroup("Free mixing") {
                    Text("Mix with the on-screen controls for free, with no time limit.").lineLimit(nil)
                }
                SettingsGroup("14-day all-access preview") {
                    Text(
                        access.previewIsActive
                            ? "All features are unlocked for \(previewDaysRemaining) more days. No subscription starts automatically."
                            : "Your preview has ended."
                    ).lineLimit(nil)
                    Text(
                        "Monthly plans include ongoing feature updates and support. Purchases work across your Apple devices."
                    ).lineLimit(nil)
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Monthly plans renew each month until you cancel them. The price above is charged each month.")
                        .lineLimit(nil)
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach([StoreAccessFeature.controllerSupport, .recording]) { feature in
                    SettingsGroup(feature.title) {
                        Text(
                            access.hasPurchase(for: feature)
                                ? "Unlimited" : access.previewIsActive ? "Included in preview" : "50 free minutes per performance"
                        )
                        .font(.caption).foregroundStyle(.secondary)
                        let offerings = access.products(for: feature)
                        if offerings.isEmpty {
                            Text(access.loading ? "Loading purchase options…" : "Purchase option unavailable")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(offerings, id: \.id) { product in
                            purchaseButton(product, title: product.id.hasSuffix(".monthly") ? "Monthly" : "Lifetime")
                            if product.id.hasSuffix(".lifetime") {
                                Text("Lifetime includes your own DJ name and logo in the app.").lineLimit(nil)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                SettingsGroup("All-in-One") {
                    if let product = access.allInOneProduct {
                        purchaseButton(product, title: "Lifetime · \(product.displayPrice)")
                        Text("Unlimited controller use and recording. Add your DJ name and logo in the app.").lineLimit(nil)
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(access.loading ? "Loading purchase option…" : "Purchase option unavailable")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if access.personalisationIsUnlocked {
                SettingsGroup("Personalisation") {
                    TextField("DJ name", text: $customDJName)
                        .onChange(of: customDJName) { _, value in
                            if value.count > 24 { customDJName = String(value.prefix(24)) }
                        }
                    Button("Choose logo") { importingLogo = true }.disabled(model.headerArtwork.saving)
                    Button("Use GenErik DJ branding", role: .destructive) {
                        Task {
                            do {
                                try await model.headerArtwork.replace(with: nil)
                                customDJName = ""
                                personalisationMessage = "GenErik DJ branding is restored."
                            } catch {
                                personalisationMessage = "The app could not remove the logo. Try again."
                            }
                        }
                    }.disabled(model.headerArtwork.saving)
                    Text(
                        "Your DJ name and logo appear in the app header and About screen."
                    ).lineLimit(nil)
                        .font(.caption).foregroundStyle(.secondary)
                    if !personalisationMessage.isEmpty {
                        Text(personalisationMessage).lineLimit(nil).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .fileImporter(
                    isPresented: $importingLogo, allowedContentTypes: [.image], allowsMultipleSelection: false
                ) { selection in
                    Task { await importLogo(selection) }
                }
            }
            if !access.developerAccess {
                Button("Restore Purchases") { Task { await access.restorePurchases() } }
                    .disabled(access.loading)
            }
            SettingsPageLink("Support", detail: "Optional tip and more apps") {
                SettingsDetailPage("Support") { SupportSettings(access: access) }
            }
            if let privacyURL = URL(string: "https://dj.generik.au/privacy") {
                Link("Privacy Policy", destination: privacyURL)
            }
            if let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") {
                Link("Terms of Use", destination: termsURL)
            }
            if !access.purchaseMessage.isEmpty {
                Text(access.purchaseMessage).lineLimit(nil).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var previewDaysRemaining: Int {
        max(0, Int(ceil(access.previewEndsAt.timeIntervalSince(access.clockNow) / 86_400)))
    }

    private func purchaseButton(_ product: Product, title: String) -> some View {
        Button {
            Task { await access.purchase(product) }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(product.displayPrice).monospacedDigit()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.disabled(access.loading)
    }

    private func importLogo(_ result: Result<[URL], Error>) async {
        do {
            guard let source = try result.get().first else { return }
            try await model.headerArtwork.replace(with: source)
            personalisationMessage = "Logo saved on this device."
        } catch HeaderArtwork.ImportError.tooLarge {
            personalisationMessage = "Choose an image of 4 MB or less."
        } catch HeaderArtwork.ImportError.unsupported {
            personalisationMessage = "Choose a supported image file."
        } catch {
            personalisationMessage = "The logo could not be saved. Choose another image and try again."
        }
    }
}
