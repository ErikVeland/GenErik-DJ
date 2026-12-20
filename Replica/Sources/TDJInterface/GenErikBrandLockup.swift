import SwiftUI

@MainActor @Observable final class HeaderArtwork {
    enum ImportError: Error { case busy, tooLarge, unsupported }

    private static let files = BackgroundFileWork(label: "org.generikdj.header-artwork")
    private static let bundledMark = Task {
        await files.run { () -> ArtworkThumbnail? in
            let package = Bundle.main.resourceURL?.appendingPathComponent(
                "GenErikDJ_TDJInterface.bundle", isDirectory: true)
            let bundle = package.flatMap { Bundle(url: $0) } ?? Bundle.module
            guard let url = bundle.url(forResource: "GenErikHeaderMark", withExtension: "png")
                ?? bundle.url(forResource: "GenErikHeaderMark", withExtension: "png", subdirectory: "HeaderArtwork")
            else { return nil }
            return ArtworkThumbnails.decodeThumbnail(url)
        }
    }
    private let logoURL: URL
    @ObservationIgnored private var read: Task<ArtworkThumbnail?, Never>?
    @ObservationIgnored private var checkedCustom = false
    private(set) var standard: ArtworkThumbnail?
    private(set) var custom: ArtworkThumbnail?
    private(set) var saving = false

    init(root: URL) {
        logoURL = root.appendingPathComponent("custom-dj-logo", isDirectory: false)
    }

    func prepare(personalised: Bool) async {
        if standard == nil { standard = await Self.bundledMark.value }
        guard personalised, !checkedCustom else { return }
        let task = read ?? Task { [logoURL] in
            await Self.files.run { ArtworkThumbnails.decodeThumbnail(logoURL) }
        }
        read = task
        let image = await task.value
        guard read == task else { return }
        read = nil
        checkedCustom = true
        custom = image
    }

    func replace(with source: URL?) async throws {
        guard !saving else { throw ImportError.busy }
        saving = true
        defer { saving = false }
        let result = await Self.files.run { [logoURL] in
            Result { () throws -> ArtworkThumbnail? in
                guard let source else {
                    do { try FileManager.default.removeItem(at: logoURL) }
                    catch let error as CocoaError where error.code == .fileNoSuchFile {}
                    return nil
                }
                let scoped = source.startAccessingSecurityScopedResource()
                defer { if scoped { source.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: source, options: .mappedIfSafe)
                guard data.count <= 4 * 1024 * 1024 else { throw ImportError.tooLarge }
                guard let image = ArtworkThumbnails.thumbnail(data) else { throw ImportError.unsupported }
                try data.write(to: logoURL, options: .atomic)
                return ArtworkThumbnail(url: logoURL, image: image)
            }
        }
        let image = try result.get()
        read = nil
        checkedCustom = true
        custom = image
    }
}

struct GenErikBrandLockup: View {
    @Bindable var model: ReplicaModel
    var showsWordmark = true
    @AppStorage(StoreAccess.customDJNameKey) private var customDJName = ""

    var body: some View {
        let artwork = model.headerArtwork
        let personalised = model.storeAccess.personalisationIsUnlocked
        let displayName = personalised && !customDJName.isEmpty ? customDJName : "GenErik DJ"
        HStack(spacing: 8) {
            Group {
                if personalised, let mark = artwork.custom {
                    Image(decorative: mark.image, scale: 1).resizable().scaledToFit()
                } else if let mark = artwork.standard {
                    Image(decorative: mark.image, scale: 1).renderingMode(.template).resizable().scaledToFit()
                } else {
                    Color.clear
                }
            }.frame(width: 32, height: 32)
            if showsWordmark {
                Text(displayName).font(.system(size: 20, weight: .bold)).lineLimit(1).fixedSize()
            }
        }.foregroundStyle(PerformancePalette.text).accessibilityElement(children: .ignore)
            .accessibilityLabel(displayName)
            .task(id: personalised) { await artwork.prepare(personalised: personalised) }
    }
}
