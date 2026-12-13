import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

package enum RekordboxXMLReadError: Error, Equatable, Sendable {
    case invalidDocument
    case unsupportedFormat
    case unsupportedEncoding
    case declarationsNotAllowed
    case limitExceeded
    case ambiguousIdentity
}

/// A read-only rekordbox export. Preserve the source bytes and vendor time values for later field mapping.
package struct RekordboxXMLDocument: Sendable {
    package struct Tempo: Sendable {
        package let start: Double
        package let bpm: Double
        package let meter: String
        package let beat: Int
    }

    package struct Mark: Sendable {
        package let name: String
        package let type: Int
        package let slot: Int
        package let start: Double
        package let end: Double?
    }

    package struct Track: Sendable {
        package let id: Int32?
        package let location: String
        package let attributes: [String: String]
        package let tempo: [Tempo]
        package let marks: [Mark]
    }

    package struct Playlist: Sendable {
        package let path: [String]
        package let trackLocations: [String]
    }

    package let source: Data
    package let productVersion: String?
    package let tracks: [Track]
    package let playlists: [Playlist]
    let folderPaths: [[String]]

    package static let maximumBytes = 32 * 1024 * 1024

    package static func read(_ data: Data, checkWorkAllowed: @escaping () throws -> Void = {}) throws -> Self {
        try checkWorkAllowed()
        guard data.count <= maximumBytes else { throw RekordboxXMLReadError.limitExceeded }
        guard !data.contains(0), let text = String(data: data, encoding: .utf8) else {
            throw RekordboxXMLReadError.unsupportedEncoding
        }
        guard !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else {
            throw RekordboxXMLReadError.declarationsNotAllowed
        }
        if let range = text.range(
            of: #"^\uFEFF?<\?xml\s+[^?]*\bencoding\s*=\s*['"]([^'"]+)['"]"#,
            options: .regularExpression)
        {
            let declaration = text[range].lowercased()
            guard ["'utf-8'", "\"utf-8\"", "'utf8'", "\"utf8\""].contains(where: { declaration.hasSuffix($0) }) else {
                throw RekordboxXMLReadError.unsupportedEncoding
            }
        }

        let root = try RekordboxXMLParser(checkWorkAllowed: checkWorkAllowed).parse(data)
        guard root.name == "DJ_PLAYLISTS" else { throw RekordboxXMLReadError.invalidDocument }
        guard root.attributes["Version"] == "1.0.0" else { throw RekordboxXMLReadError.unsupportedFormat }
        let collection = try root.single("COLLECTION")
        let playlistRoot = try root.single("PLAYLISTS").single("NODE")
        guard playlistRoot.attributes["Type"] == "0", playlistRoot.attributes["Name"] == "ROOT" else {
            throw RekordboxXMLReadError.invalidDocument
        }

        var tracks: [Track] = []
        var trackIDs: [Int32: String] = [:]
        var locations = Set<String>()
        for element in try collection.countedChildren(named: "TRACK", count: "Entries") {
            try checkWorkAllowed()
            let track = try readTrack(element, checkWorkAllowed: checkWorkAllowed)
            guard locations.insert(track.location).inserted else { throw RekordboxXMLReadError.ambiguousIdentity }
            if let id = track.id {
                guard trackIDs.updateValue(track.location, forKey: id) == nil else {
                    throw RekordboxXMLReadError.ambiguousIdentity
                }
            }
            tracks.append(track)
        }
        var playlists: [Playlist] = []
        var folderPaths: [[String]] = []
        try readPlaylists(
            playlistRoot, path: [], trackIDs: trackIDs, locations: locations, playlists: &playlists,
            folderPaths: &folderPaths,
            checkWorkAllowed: checkWorkAllowed)
        try checkWorkAllowed()
        return .init(
            source: data, productVersion: root.children.first { $0.name == "PRODUCT" }?.attributes["Version"],
            tracks: tracks, playlists: playlists, folderPaths: folderPaths)
    }

    private static func readTrack(_ element: RekordboxXMLParser.Element, checkWorkAllowed: () throws -> Void) throws
        -> Track
    {
        let attributes = element.attributes
        let id = try attributes["TrackID"].map { raw in
            guard let value = Int32(raw) else { throw RekordboxXMLReadError.invalidDocument }
            return value
        }
        let tempo = try element.children(named: "TEMPO").map {
            try checkWorkAllowed()
            return try readTempo($0)
        }
        let marks = try element.children(named: "POSITION_MARK").map {
            try checkWorkAllowed()
            return try readMark($0)
        }
        let slots = marks.map(\.slot).filter { $0 >= 0 }
        guard Set(tempo.map(\.start)).count == tempo.count, Set(slots).count == slots.count else {
            throw RekordboxXMLReadError.ambiguousIdentity
        }
        return .init(
            id: id, location: try mediaLocation(attributes["Location"]), attributes: attributes,
            tempo: tempo, marks: marks)
    }

    private static func readTempo(_ element: RekordboxXMLParser.Element) throws -> Tempo {
        let attributes = element.attributes
        let start = try nonnegativeNumber(attributes["Inizio"])
        let bpm = try nonnegativeNumber(attributes["Bpm"])
        let meter = attributes["Metro"] ?? ""
        let meterParts = meter.split(separator: "/", omittingEmptySubsequences: false)
        guard bpm > 0, meterParts.count == 2,
            let beatsPerBar = Int(meterParts[0]), beatsPerBar > 0,
            let beatUnit = Int(meterParts[1]), beatUnit > 0,
            let beat = attributes["Battito"].flatMap({ Int($0) }), (1...beatsPerBar).contains(beat)
        else { throw RekordboxXMLReadError.invalidDocument }
        return .init(start: start, bpm: bpm, meter: meter, beat: beat)
    }

    private static func readMark(_ element: RekordboxXMLParser.Element) throws -> Mark {
        let attributes = element.attributes
        guard let type = attributes["Type"].flatMap({ Int($0) }), (0...4).contains(type),
            let slot = attributes["Num"].flatMap({ Int($0) }), slot >= -1
        else { throw RekordboxXMLReadError.invalidDocument }
        let start = try nonnegativeNumber(attributes["Start"])
        let end = type == 4 ? try nonnegativeNumber(attributes["End"]) : nil
        if let end, end <= start { throw RekordboxXMLReadError.invalidDocument }
        return .init(name: attributes["Name"] ?? "", type: type, slot: slot, start: start, end: end)
    }

    private static func readPlaylists(
        _ node: RekordboxXMLParser.Element, path: [String], trackIDs: [Int32: String], locations: Set<String>,
        playlists: inout [Playlist], folderPaths: inout [[String]], checkWorkAllowed: () throws -> Void
    ) throws {
        try checkWorkAllowed()
        switch node.attributes["Type"] {
        case "0":
            guard node.children(named: "TRACK").isEmpty else { throw RekordboxXMLReadError.invalidDocument }
            if !path.isEmpty { folderPaths.append(path) }
            var names = Set<String>()
            for child in try node.countedChildren(named: "NODE", count: "Count") {
                guard let name = child.attributes["Name"], !name.isEmpty else {
                    throw RekordboxXMLReadError.invalidDocument
                }
                guard names.insert(name).inserted else { throw RekordboxXMLReadError.ambiguousIdentity }
                try readPlaylists(
                    child, path: path + [name], trackIDs: trackIDs, locations: locations, playlists: &playlists,
                    folderPaths: &folderPaths,
                    checkWorkAllowed: checkWorkAllowed)
            }
        case "1":
            guard node.children(named: "NODE").isEmpty,
                let keyType = node.attributes["KeyType"], keyType == "0" || keyType == "1"
            else { throw RekordboxXMLReadError.invalidDocument }
            let members = try node.countedChildren(named: "TRACK", count: "Entries").map { reference in
                try checkWorkAllowed()
                let key = reference.attributes["Key"]
                if keyType == "0" {
                    guard let id = key.flatMap({ Int32($0) }), let location = trackIDs[id] else {
                        throw RekordboxXMLReadError.invalidDocument
                    }
                    return location
                }
                let location = try mediaLocation(key)
                guard locations.contains(location) else { throw RekordboxXMLReadError.invalidDocument }
                return location
            }
            playlists.append(.init(path: path, trackLocations: members))
        default:
            throw RekordboxXMLReadError.invalidDocument
        }
    }

    private static func nonnegativeNumber(_ raw: String?) throws -> Double {
        guard let raw, let value = Double(raw.replacingOccurrences(of: ",", with: ".")),
            value.isFinite, value >= 0
        else { throw RekordboxXMLReadError.invalidDocument }
        return value
    }

    private static func mediaLocation(_ raw: String?) throws -> String {
        guard let raw, raw.removingPercentEncoding != nil, let url = URLComponents(string: raw),
            url.scheme?.lowercased() == "file", ["", "localhost"].contains(url.host?.lowercased() ?? ""),
            url.port == nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
            let path = url.percentEncodedPath.removingPercentEncoding, path.hasPrefix("/"), !path.contains("\0")
        else { throw RekordboxXMLReadError.invalidDocument }
        var components: [Substring] = []
        for part in path.split(separator: "/") {
            if part == "." { continue }
            if part == ".." {
                _ = components.popLast()
            } else {
                components.append(part)
            }
        }
        guard !components.isEmpty else { throw RekordboxXMLReadError.invalidDocument }
        return ("/" + components.joined(separator: "/")).precomposedStringWithCanonicalMapping
    }
}

private final class RekordboxXMLParser: NSObject, XMLParserDelegate {
    struct Element {
        let name: String
        let attributes: [String: String]
        var children: [Element] = []

        func children(named name: String) -> [Element] {
            children.filter { $0.name == name }
        }

        func single(_ name: String) throws -> Element {
            let elements = children(named: name)
            guard elements.count == 1, let element = elements.first else { throw RekordboxXMLReadError.invalidDocument }
            return element
        }

        func countedChildren(named name: String, count: String) throws -> [Element] {
            let elements = children(named: name)
            guard attributes[count].flatMap({ Int($0) }) == elements.count else {
                throw RekordboxXMLReadError.invalidDocument
            }
            return elements
        }
    }

    private var stack: [Element] = []
    private var count = 0
    private var root: Element?
    private var failure: (any Error)?
    private let checkWorkAllowed: () throws -> Void

    init(checkWorkAllowed: @escaping () throws -> Void) {
        self.checkWorkAllowed = checkWorkAllowed
    }

    func parse(_ data: Data) throws -> Element {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        let parsed = parser.parse()
        if let failure { throw failure }
        guard parsed, let root else { throw RekordboxXMLReadError.invalidDocument }
        return root
    }

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        guard count < 400_000, stack.count < 32, attributes.count <= 64 else {
            failure = RekordboxXMLReadError.limitExceeded
            parser.abortParsing()
            return
        }
        if count.isMultiple(of: 256) {
            do { try checkWorkAllowed() } catch {
                failure = error
                parser.abortParsing()
                return
            }
        }
        count += 1
        stack.append(.init(name: name, attributes: attributes))
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard let element = stack.popLast() else { return }
        if stack.isEmpty {
            root = element
        } else {
            stack[stack.count - 1].children.append(element)
        }
    }
}
