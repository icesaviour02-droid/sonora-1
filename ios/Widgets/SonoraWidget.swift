import SwiftUI
import UIKit
import WidgetKit

private struct PlaybackEntry: TimelineEntry {
    let date: Date
    let playback: WidgetPlayback?
}

private struct PlaybackTimeline: TimelineProvider {
    func placeholder(in context: Context) -> PlaybackEntry {
        PlaybackEntry(date: .now, playback: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlaybackEntry) -> Void) {
        completion(PlaybackEntry(date: .now, playback: WidgetPlayback.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaybackEntry>) -> Void) {
        completion(Timeline(entries: [PlaybackEntry(date: .now, playback: WidgetPlayback.read())], policy: .never))
    }
}

private enum WidgetMetrics {
    static let smallPadding: CGFloat = 14
    static let mediumPadding: CGFloat = 16
    static let largePadding: CGFloat = 18

    static let smallArtwork: CGFloat = 54
    static let mediumArtwork: CGFloat = 118
    static let largeArtwork: CGFloat = 152

    static let smallCornerRadius: CGFloat = 12
    static let mediumCornerRadius: CGFloat = 16
    static let largeCornerRadius: CGFloat = 20

    static let badgeSize: CGFloat = 30
    static let largeBadgeSize: CGFloat = 34
}

/// Home Screen media widgets styled after Control Center's Now Playing module.
@main struct SonoraWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetPlayback.kind, provider: PlaybackTimeline()) { entry in
            PlaybackWidgetView(playback: entry.playback)
        }
        .configurationDisplayName("ios-now-playing")
        .description("ios-widget-description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct PlaybackWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let playback: WidgetPlayback?

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                mediumLayout
            case .systemLarge:
                largeLayout
            default:
                smallLayout
            }
        }
        .foregroundStyle(.white)
        .widgetURL(URL(string: "sonora://nowplaying"))
        .containerBackground(for: .widget) {
            backdrop
        }
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                cover(cornerRadius: WidgetMetrics.smallCornerRadius)
                    .frame(width: WidgetMetrics.smallArtwork, height: WidgetMetrics.smallArtwork)
                Spacer(minLength: 4)
                audioBadge(size: WidgetMetrics.badgeSize, iconSize: 13)
            }
            Spacer(minLength: 6)
            metadata(titleSize: 14.5, artistSize: 13, titleLines: 1, showAlbum: false)
            Spacer(minLength: 4)
            controls(skipSize: 16, playSize: 21, height: 34)
        }
        .padding(WidgetMetrics.smallPadding)
    }

    private var mediumLayout: some View {
        HStack(alignment: .center, spacing: 14) {
            cover(cornerRadius: WidgetMetrics.mediumCornerRadius)
                .frame(width: WidgetMetrics.mediumArtwork, height: WidgetMetrics.mediumArtwork)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    audioBadge(size: WidgetMetrics.badgeSize, iconSize: 13)
                }
                Spacer(minLength: 4)
                metadata(titleSize: 16, artistSize: 14, titleLines: 1, showAlbum: false)
                Spacer(minLength: 6)
                controls(skipSize: 17, playSize: 22, height: 38)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .padding(WidgetMetrics.mediumPadding)
    }

    private var largeLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                cover(cornerRadius: WidgetMetrics.largeCornerRadius)
                    .frame(width: WidgetMetrics.largeArtwork, height: WidgetMetrics.largeArtwork)
                Spacer(minLength: 8)
                audioBadge(size: WidgetMetrics.largeBadgeSize, iconSize: 15)
            }
            Spacer(minLength: 14)
            metadata(titleSize: 21, artistSize: 17, titleLines: 2, showAlbum: true)
            Spacer(minLength: 10)
            controls(skipSize: 22, playSize: 28, height: 50)
        }
        .padding(WidgetMetrics.largePadding)
    }

    private func audioBadge(size: CGFloat, iconSize: CGFloat) -> some View {
        Button(intent: WidgetAirPlayIntent()) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(renderingMode == .fullColor ? 0.16 : 0.12))
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                    }
                Image(systemName: playback?.routeSymbol ?? "airplayaudio")
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(playback?.routeName ?? String(localized: "ios-now-playing")))
    }

    private func metadata(titleSize: CGFloat, artistSize: CGFloat, titleLines: Int, showAlbum: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let playback {
                Text(playback.title)
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(titleLines)
                Text(playback.artist)
                    .font(.system(size: artistSize, weight: .regular))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
                if showAlbum, let album = playback.album, !album.isEmpty {
                    Text(album)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                        .padding(.top, 1)
                }
            } else {
                Text("ios-now-playing")
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("ios-widget-empty")
                    .font(.system(size: artistSize, weight: .regular))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .minimumScaleFactor(0.85)
    }

    private func cover(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return ZStack {
            Color.white.opacity(0.10)
            if let data = playback?.artwork, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: cornerRadius + 6, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
        }
        .shadow(color: Color.black.opacity(0.28), radius: 6, x: 0, y: 2)
        .accessibilityHidden(true)
    }

    private func controls(skipSize: CGFloat, playSize: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            control(.previous, symbol: "backward.fill", size: skipSize, height: height, label: "ios-previous")
            control(
                .toggle,
                symbol: playback?.playing == true ? "pause.fill" : "play.fill",
                size: playSize,
                height: height,
                label: playback?.playing == true ? "ios-pause" : "ios-play"
            )
            control(.next, symbol: "forward.fill", size: skipSize, height: height, label: "ios-next")
        }
        .frame(maxWidth: .infinity)
        .opacity(playback == nil ? 0.85 : 1)
    }

    private func control(
        _ action: WidgetTransport,
        symbol: String,
        size: CGFloat,
        height: CGFloat,
        label: LocalizedStringKey
    ) -> some View {
        Button(intent: WidgetTransportIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private var backdrop: some View {
        let baseDark = Color(red: 0.11, green: 0.12, blue: 0.14)
        let deepDark = Color(red: 0.08, green: 0.09, blue: 0.11)
        let tint: Color = if let r = playback?.tintRed, let g = playback?.tintGreen, let b = playback?.tintBlue {
            Color(red: r, green: g, blue: b)
        } else {
            Color(white: 0.30)
        }
        return ZStack {
            LinearGradient(
                colors: [tint.opacity(0.62), baseDark, deepDark],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [tint.opacity(0.36), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: family == .systemLarge ? 320 : 190
            )
        }
    }
}
