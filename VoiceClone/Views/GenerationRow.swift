import SwiftUI

/// A saved clip: play/stop, its text and settings, and a share button.
struct GenerationRow: View {
    let generation: Generation
    let library: ClipLibrary

    @State private var shareFile: ShareFile?
    @State private var isPreparingShare = false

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

            Button {
                Task { await share() }
            } label: {
                if isPreparingShare {
                    ProgressView()
                } else {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            .buttonStyle(.borderless)
            .disabled(isPreparingShare)
            .accessibilityLabel("Share or save")
        }
        .sheet(item: $shareFile) { file in
            ActivityView(items: [file.url]) { shareFile = nil }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .swipeActions {
            Button("Delete", role: .destructive) {
                Task { await library.delete(generation) }
            }
        }
    }

    private func share() async {
        isPreparingShare = true
        defer { isPreparingShare = false }
        do {
            shareFile = ShareFile(url: try await library.prepareShareFile(for: generation))
        } catch {
            library.errorMessage = error.localizedDescription
        }
    }

    private var meta: String {
        let settings = String(format: "E %.2f · P %.2f · R %.2f",
                              generation.exaggeration, generation.cfgWeight, generation.temperature)
        return "\(generation.durationSeconds.clockString) · \(generation.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(settings)"
    }
}

private struct ShareFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The standard iOS share sheet (WhatsApp, Messages, AirDrop, Save to Files…).
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    var onFinish: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in onFinish() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
