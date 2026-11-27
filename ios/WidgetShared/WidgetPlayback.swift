import AppIntents
import Foundation

/// The lightweight player state shared by the app and its widget extension.
struct WidgetPlayback: Codable, Equatable {
    static let kind = "SonoraNowPlaying"
    static let extensionSuffix = ".widgets"
    static let defaultGroup = "group.org.sonorahq.iphone.development"
    static let userDefaultsKey = "sonora.widget.playback.v1"

    var trackID: String? = nil
    var title: String
    var artist: String
    var album: String?
    var playing: Bool
    var artwork: Data?
    var tintRed: Double?
    var tintGreen: Double?
    var tintBlue: Double?
    var routeSymbol: String? = nil
    var routeName: String? = nil
    var updatedAt: TimeInterval? = nil

    static var stateURL: URL? { stateURLs.first }

    private static var candidateGroups: [String] {
        appGroupCandidates(for: Bundle.main.bundleIdentifier ?? "")
    }

    private static var stateURLs: [URL] {
        let files = FileManager.default
        return candidateGroups.compactMap { groupID in
            files.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
                .appendingPathComponent("now-playing-widget.json")
        }
    }

    /// Resolves App Group identifiers across Xcode, iLoader, and SideStore bundle-ID rewrites.
    static func appGroupCandidates(for bundle: String) -> [String] {
        var candidates: [String] = []
        func appendUnique(_ value: String) {
            guard !value.isEmpty, !candidates.contains(value) else { return }
            candidates.append(value)
        }
        if !bundle.isEmpty {
            let rawParts = bundle.split(separator: ".").map(String.init)
            let extensionTokens: Set<String> = ["widgets", "sonorawidgets", "widget"]
            let withoutExtension = rawParts.filter { !extensionTokens.contains($0.lowercased()) }
            let stripped = withoutExtension.joined(separator: ".")
            appendUnique("group." + stripped)
            if withoutExtension.count > 4 {
                appendUnique("group." + withoutExtension.dropLast().joined(separator: "."))
            }
            if rawParts.count > 4 {
                appendUnique("group." + rawParts.dropLast().joined(separator: "."))
            }
            if withoutExtension.count >= 4 {
                let base = withoutExtension.prefix(4).joined(separator: ".")
                appendUnique("group." + base)
                if let team = withoutExtension.dropFirst(4).first {
                    appendUnique("group." + base + "." + team)
                    appendUnique("group." + team + "." + base)
                }
            }
        }
        appendUnique(defaultGroup)
        return candidates
    }

    @discardableResult
    static func write(_ state: WidgetPlayback?) -> Bool {
        var wrote = false
        let files = FileManager.default
        if var state {
            state.updatedAt = Date().timeIntervalSince1970
            guard let data = try? JSONEncoder().encode(state) else { return false }
            for url in stateURLs {
                do {
                    try data.write(to: url, options: .atomic)
                    wrote = true
                } catch {}
            }
            for groupID in candidateGroups {
                guard let defaults = UserDefaults(suiteName: groupID) else { continue }
                defaults.set(data, forKey: userDefaultsKey)
                defaults.synchronize()
                wrote = true
            }
        } else {
            for url in stateURLs {
                if files.fileExists(atPath: url.path) {
                    try? files.removeItem(at: url)
                    wrote = true
                }
            }
            for groupID in candidateGroups {
                guard let defaults = UserDefaults(suiteName: groupID) else { continue }
                defaults.removeObject(forKey: userDefaultsKey)
                defaults.synchronize()
                wrote = true
            }
        }
        return wrote
    }

    static func read() -> Self? {
        var newest: Self?
        var newestTimestamp: TimeInterval = -.infinity
        let decoder = JSONDecoder()

        func consider(_ data: Data) {
            guard let decoded = try? decoder.decode(Self.self, from: data) else { return }
            let timestamp = decoded.updatedAt ?? 0
            if newest == nil || timestamp >= newestTimestamp {
                newest = decoded
                newestTimestamp = timestamp
            }
        }

        for url in stateURLs {
            if let data = try? Data(contentsOf: url) { consider(data) }
        }
        for groupID in candidateGroups {
            if let data = UserDefaults(suiteName: groupID)?.data(forKey: userDefaultsKey) { consider(data) }
        }
        return newest
    }
}

#if !SONORA_WIDGET_EXTENSION
extension Notification.Name {
    static let sonoraPresentRoutePicker = Notification.Name("sonora.presentRoutePicker")
}
#endif

enum WidgetTransport: String, AppEnum {
    case previous, toggle, next

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "ios-widget-transport")
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .previous: "ios-previous", .toggle: "ios-widget-toggle", .next: "ios-next"
    ]
}

/// AudioPlaybackIntent routes widget actions to the app's existing player in the background.
struct WidgetTransportIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "ios-widget-transport"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    @Parameter(title: "ios-widget-transport") var action: WidgetTransport

    init() {}
    init(_ action: WidgetTransport) { self.action = action }

    @MainActor func perform() async throws -> some IntentResult {
        #if !SONORA_WIDGET_EXTENSION
        try await WidgetPlayer.perform(action)
        #endif
        return .result()
    }
}

/// Opens Sonora to present the native iOS AirPlay and speaker route picker from a widget tap.
struct WidgetAirPlayIntent: AppIntent {
    static let title: LocalizedStringResource = "ios-now-playing"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    init() {}

    @MainActor func perform() async throws -> some IntentResult {
        #if !SONORA_WIDGET_EXTENSION
        WidgetPlayer.presentRoutePicker()
        #endif
        return .result()
    }
}
