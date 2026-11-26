import AppIntents
import Foundation

/// The lightweight player state shared by the app and its widget extension.
struct WidgetPlayback: Codable, Equatable {
    static let kind = "SonoraNowPlaying"
    static let extensionSuffix = ".widgets"
    static let defaultGroup = "group.org.sonorahq.iphone.development"

    var title: String
    var artist: String
    var album: String?
    var playing: Bool
    var artwork: Data?
    var tintRed: Double?
    var tintGreen: Double?
    var tintBlue: Double?

    static var stateURL: URL? {
        let files = FileManager.default
        let bundle = Bundle.main.bundleIdentifier ?? ""
        for groupID in appGroupCandidates(for: bundle) {
            if let container = files.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                return container.appendingPathComponent("now-playing-widget.json")
            }
        }
        return nil
    }

    /// Resolves App Group identifiers across Xcode, iLoader, and SideStore bundle-ID rewrites.
    private static func appGroupCandidates(for bundle: String) -> [String] {
        var candidates: [String] = []
        if !bundle.isEmpty {
            // Handles `<appID>.widgets`, `<appID>.widgets.<team>`, and `<appID>.<team>.widgets`.
            let stripped = bundle.replacingOccurrences(of: extensionSuffix, with: "")
            candidates.append("group." + stripped)
            let parts = stripped.split(separator: ".")
            if parts.count > 4 {
                candidates.append("group." + parts.dropLast().joined(separator: "."))
            }
        }
        if !candidates.contains(defaultGroup) {
            candidates.append(defaultGroup)
        }
        return candidates
    }

    static func read() -> Self? {
        guard let stateURL, let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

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
