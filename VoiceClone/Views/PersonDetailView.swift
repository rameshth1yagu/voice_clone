import SwiftUI

/// One person's recordings, plus the way into "speak in their voice".
struct PersonDetailView: View {
    let person: Person

    @Environment(AppState.self) private var appState
    @State private var player = AudioPlayer()
    @State private var samples: [VoiceSample] = []
    @State private var audioCache: [String: Data] = [:]
    @State private var loadingSampleID: String?
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    @State private var showingRecorder = false
    @State private var showingSpeak = false

    private var totalSeconds: TimeInterval { samples.reduce(0) { $0 + $1.durationSeconds } }

    var body: some View {
        List {
            Section {
                Button {
                    player.stop()
                    showingSpeak = true
                } label: {
                    Label("Type text to hear it in \(person.name)'s voice", systemImage: "text.bubble.fill")
                        .font(.headline)
                }
                .disabled(samples.isEmpty)
            } footer: {
                Text(voiceQualityHint)
            }

            Section(samples.isEmpty ? "Recordings" : "Recordings (\(samples.count) · \(totalSeconds.clockString))") {
                ForEach(samples) { sample in
                    SampleRow(
                        sample: sample,
                        isPlaying: player.playingID == sample.id,
                        isLoading: loadingSampleID == sample.id
                    ) {
                        Task { await togglePlayback(sample) }
                    }
                }
                .onDelete { offsets in
                    let toDelete = offsets.map { samples[$0] }
                    Task { for sample in toDelete { await delete(sample) } }
                }
            }
        }
        .contentMargins(.bottom, 96, for: .scrollContent)
        .overlay {
            if hasLoaded && samples.isEmpty {
                ContentUnavailableView(
                    "No recordings yet",
                    systemImage: "waveform",
                    description: Text("Tap the microphone and ask \(person.name) to read the sentence on screen.")
                )
                .padding(.top, 120)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            FloatingActionButton(systemImage: "mic.fill", accessibilityLabel: "Record new sample", tint: .red) {
                player.stop()
                showingRecorder = true
            }
        }
        .navigationTitle(person.name)
        .refreshable { await load() }
        .task { await load() }
        .onDisappear { player.stop() }
        .sheet(isPresented: $showingRecorder) {
            RecordSampleSheet(person: person) {
                Task { await load() }
            }
        }
        .sheet(isPresented: $showingSpeak) {
            SpeakSheet(person: person)
        }
        .errorAlert($errorMessage)
    }

    private var voiceQualityHint: String {
        switch totalSeconds {
        case 0: "Record at least one sample first."
        case ..<10: "Ready, but more audio helps. Aim for 10–30 seconds in total."
        default: "Ready. The server builds the voice from these recordings."
        }
    }

    private func load() async {
        do {
            samples = try await appState.service.listSamples(personID: person.id)
        } catch {
            errorMessage = error.localizedDescription
        }
        hasLoaded = true
    }

    private func togglePlayback(_ sample: VoiceSample) async {
        if player.playingID == sample.id {
            player.stop()
            return
        }
        do {
            let data: Data
            if let cached = audioCache[sample.id] {
                data = cached
            } else {
                loadingSampleID = sample.id
                defer { loadingSampleID = nil }
                data = try await appState.service.sampleAudio(personID: person.id, sampleID: sample.id)
                audioCache[sample.id] = data
            }
            try player.play(data, id: sample.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ sample: VoiceSample) async {
        if player.playingID == sample.id { player.stop() }
        do {
            try await appState.service.deleteSample(personID: person.id, sampleID: sample.id)
            samples.removeAll { $0.id == sample.id }
            audioCache[sample.id] = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SampleRow: View {
    let sample: VoiceSample
    let isPlaying: Bool
    let isLoading: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                ZStack {
                    if isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .frame(width: 36)

                VStack(alignment: .leading, spacing: 4) {
                    Text(sample.prompt ?? "Free speech")
                        .font(.subheadline)
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                    Text("\(sample.durationSeconds.clockString) · \(sample.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityLabel(isPlaying ? "Stop recording" : "Play recording")
    }
}

#Preview {
    NavigationStack {
        PersonDetailView(person: Person(id: "1", name: "Asha Kumar", createdAt: .now, sampleCount: 0, totalSeconds: 0))
    }
    .environment(AppState())
}
