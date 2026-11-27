import SwiftUI

/// Owns the single shared graph of app stores so SwiftUI scenes and background AppIntents use identical instances.
@MainActor
final class AppServices {
    static let shared = AppServices()

    let account: AccountStore
    let library: LibraryStore
    let localLibrary: LocalLibraryStore
    let settings: SettingsStore
    let downloads: DownloadsStore
    let playback: PlaybackController
    let youtube: YouTubeSearch
    let catalog: CatalogStore
    let fonts: FontLibrary
    let appearance: AppearanceStore
    let poTokenMinter: PoTokenMinter
    let listening: ListeningSession

    private init() {
        let settings = SettingsStore()
        let downloads = DownloadsStore()
        let library = LibraryStore()
        let localLibrary = LocalLibraryStore()
        let account = AccountStore()
        let catalog = CatalogStore()
        catalog.downloads = downloads
        let playback = PlaybackController(downloads: downloads, settings: settings)
        #if DEBUG
        // Review launches use the real production toggle, without changing Release preferences.
        if ProcessInfo.processInfo.arguments.contains("--sonora-review-url") {
            downloads.offlineMode = ProcessInfo.processInfo.arguments.contains("--sonora-review-offline")
        }
        #endif
        self.settings = settings
        self.downloads = downloads
        self.library = library
        self.localLibrary = localLibrary
        self.account = account
        self.catalog = catalog
        self.playback = playback
        self.youtube = YouTubeSearch()
        self.fonts = FontLibrary()
        self.appearance = AppearanceStore()
        self.poTokenMinter = PoTokenMinter()
        self.listening = ListeningSession()

        WidgetPlayer.library = library
        WidgetPlayer.localLibrary = localLibrary
        WidgetPlayer.downloads = downloads
        WidgetPlayer.playback = playback
        WidgetPlayer.account = account
        WidgetPlayer.catalog = catalog
        WidgetPlayer.poTokenMinter = poTokenMinter
    }
}

/// Native iPhone entry point, independent of the desktop GPUI runtime.
@main
struct SonoraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    private let services = AppServices.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(services.account)
                .environment(services.library)
                .environment(services.localLibrary)
                .environment(services.settings)
                .environment(services.playback)
                .environment(services.youtube)
                .environment(services.downloads)
                .environment(services.catalog)
                .environment(services.fonts)
                .environment(services.listening)
                .environment(\.appTypeface, services.settings.typefaceID)
                .fontDesign(services.settings.typefaceID == "rounded" ? .rounded : .default)
                .font(InterfaceTypography.font(.body, typeface: services.settings.typefaceID))
                .tint(services.appearance.color(for: services.settings.accent))
                .onChange(of: services.downloads.artworkRevision) { _, _ in
                    services.playback.refreshArtwork()
                    services.appearance.updateArtwork(services.settings.accent == .artwork ? services.playback.current?.displayArtworkURL : nil)
                }
                .onChange(of: services.downloads.isOffline, initial: true) { _, offline in
                    services.listening.connectivityChanged(offline: offline, manual: services.downloads.offlineMode)
                    services.playback.connectivityChanged()
                    services.poTokenMinter.connectivityChanged()
                    if !offline {
                        services.downloads.resumeQueue()
                        services.account.retryRestore()
                        services.catalog.loadHome(force: true)
                    }
                }
                .onChange(of: services.account.revision) { _, _ in services.listening.leave() }
                .onChange(of: services.downloads.offlineMode) { _, manual in
                    if manual { services.listening.connectivityChanged(offline: true, manual: true) }
                }
                .onChange(of: services.settings.lyricsSources) { _, _ in services.downloads.resumeQueue() }
                .onChange(of: services.settings.audioConfigurationKey, initial: true) { _, _ in services.playback.applyAudioGain() }
                .onChange(of: services.playback.current?.displayArtworkURL, initial: true) { _, url in
                    services.appearance.updateArtwork(services.settings.accent == .artwork ? url : nil)
                }
                .onChange(of: services.settings.accent) { _, accent in
                    services.appearance.updateArtwork(accent == .artwork ? services.playback.current?.displayArtworkURL : nil)
                }
                .task {
                    services.poTokenMinter.start()
                    services.settings.retryScrobbles()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        services.downloads.resumeQueue()
                        services.settings.retryScrobbles()
                        services.account.rotateCookiesIfSignedIn()
                    }
                }
        }
    }
}
