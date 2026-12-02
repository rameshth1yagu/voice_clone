import SwiftUI

/// A saved clip: play/stop, its text and settings, and a share button.
struct GenerationRow: View {
    let generation: Generation
    let library: ClipLibrary

    private var isPlaying: Bool { library.player.playingID == generation.id }
    private var isLoading: Bool { library.loadingID == generation.id }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Task { await library.togglePlayback(generation) }
            } label: {
                ZStack {
                    if isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title)
                    }
                }
                .frame(width: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isPlaying ? "Stop" : "Play")

            VStack(alignment: .leading, spacing: 4) {
                Text(generation.text)
                    .font(.subheadline)
                    .lineLimit(2)
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            let item = library.shareItem(for: generation)
            ShareLink(item: item, preview: SharePreview(item.title, image: Image(systemName: "waveform"))) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Share or save")
        }
        .swipeActions {
            Button("Delete", role: .destructive) {
                Task { await library.delete(generation) }
            }
        }
    }

    private var meta: String {
        let settings = String(format: "E %.2f · P %.2f · R %.2f",
                              generation.exaggeration, generation.cfgWeight, generation.temperature)
        return "\(generation.durationSeconds.clockString) · \(generation.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(settings)"
    }
}
