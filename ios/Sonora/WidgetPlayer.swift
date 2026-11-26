import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit
import WidgetKit

/// Connects background widget intents to the same controller used by the app and Lock Screen.
@MainActor enum WidgetPlayer {
    static weak var playback: PlaybackController?
    static weak var library: LibraryStore?
    static weak var downloads: DownloadsStore?
    static weak var account: AccountStore?
    static weak var poTokenMinter: PoTokenMinter?

    private static let stateURL = WidgetPlayback.stateURL
    private static var previous: WidgetPlayback?
    private static weak var artwork: UIImage?
    private static var artworkData: Data?
    private static var artworkTint: (Double, Double, Double)?

    static func perform(_ action: WidgetTransport) async throws {
        guard let playback, let library, let downloads else { throw CocoaError(.featureUnsupported) }
        poTokenMinter?.start()
        await downloads.waitForRestoration()
        if !library.isLoaded { await library.load() }
        if let account, account.name == nil { await account.restore() }

        var seen = Set<String>()
        let combined = (library.tracks + downloads.completedTracks).filter { seen.insert($0.id).inserted }
        if library.isLoaded || !combined.isEmpty {
            playback.synchronizeLibrary(with: combined)
        }
        guard playback.current != nil else { return }

        let priorTrackID = playback.current?.id
        switch action {
        case .previous: playback.previous()
        case .toggle: playback.toggle()
        case .next: playback.next()
        }

        // Let async AVAudioSession activation, stream resolution, and cover loading settle on cold wake.
        for _ in 0..<30 {
            let needsAudio = playback.sessionWantsPlayback && !playback.isPlaying && playback.error == nil
            let trackChanged = playback.current?.id != priorTrackID
            let needsCover = playback.current?.displayArtworkURL != nil && playback.currentArtwork == nil
            if (!needsAudio && (!trackChanged || !needsCover)) || Task.isCancelled {
                break
            }
            try? await Task.sleep(for: .milliseconds(100))
        }

        publish(
            track: playback.current,
            playing: playback.sessionWantsPlayback,
            image: playback.current == nil ? nil : playback.currentArtwork
        )
    }

    /// Cache the small cover and adaptive tint so repeated progress updates do no image work or disk writes.
    static func publish(track: MusicTrack?, playing: Bool, image: UIImage?) {
        guard let url = stateURL else { return }
        if let image, artwork !== image {
            artwork = image
            artworkData = thumbnail(image)
            artworkTint = sampleTint(from: image)
        } else if image == nil {
            artwork = nil
            artworkData = nil
            artworkTint = nil
        }

        let state = track.map {
            WidgetPlayback(
                title: $0.title,
                artist: $0.artist,
                album: $0.albumTitle,
                playing: playing,
                artwork: artworkData,
                tintRed: artworkTint?.0,
                tintGreen: artworkTint?.1,
                tintBlue: artworkTint?.2
            )
        }
        guard state != previous || (state == nil && FileManager.default.fileExists(atPath: url.path)) else { return }
        do {
            if let state {
                try JSONEncoder().encode(state).write(to: url, options: .atomic)
            } else if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            previous = state
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetPlayback.kind)
        } catch {
            // Leave the last valid snapshot in place when the shared container is temporarily unavailable.
        }
    }

    private static func thumbnail(_ image: UIImage) -> Data? {
        let side: CGFloat = 384
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: side, height: side)
        let scale = max(side / max(1, image.size.width), side / max(1, image.size.height))
        let width = image.size.width * scale
        let height = image.size.height * scale
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(x: (side - width) / 2, y: (side - height) / 2, width: width, height: height))
        }
    }

    private static func sampleTint(from image: UIImage) -> (Double, Double, Double)? {
        guard let ciImage = CIImage(image: image) else { return nil }
        let average = CIFilter.areaAverage()
        average.inputImage = ciImage
        average.extent = ciImage.extent
        guard let output = average.outputImage else { return nil }
        var rgba = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.useSoftwareRenderer: true]).render(
            output,
            toBitmap: &rgba,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        let sample = UIColor(
            red: CGFloat(rgba[0]) / 255,
            green: CGFloat(rgba[1]) / 255,
            blue: CGFloat(rgba[2]) / 255,
            alpha: 1
        )
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        guard sample.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return nil
        }
        // Keep muted/neutral covers as rich charcoal glass while vivid covers cast a Control Center wash.
        let tunedSaturation = saturation > 0.10 ? min(max(saturation * 1.15, 0.35), 0.78) : 0.04
        let tunedBrightness = saturation > 0.10 ? min(max(brightness, 0.42), 0.72) : 0.36
        let tuned = UIColor(hue: hue, saturation: tunedSaturation, brightness: tunedBrightness, alpha: 1)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        tuned.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return (Double(r), Double(g), Double(b))
    }
}
