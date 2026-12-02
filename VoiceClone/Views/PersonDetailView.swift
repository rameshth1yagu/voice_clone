import SwiftUI

/// One person's recordings and generated clips, plus the way into "speak in their voice".
struct PersonDetailView: View {
    @Environment(AppState.self) private var appState
    @State private var person: Person
    @State private var player: AudioPlayer
    @State private var library: ClipLibrary
    @State private var samples: [VoiceSample] = []
    @State private var audioCache: [String: Data] = [:]
    @State private var loadingSampleID: String?
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    @State private var showingRecorder = false
    @State private var showingSpeak = false

    init(person: Person, service: VoiceService) {
        let player = AudioPlayer()
        _person = State(initialValue: person)
        _player = State(initialValue: player)
        _library = State(initialValue: ClipLibrary(person: person, service: service, player: player))
    }

    private var totalSeconds: TimeInterval { samples.reduce(0) { $0 + $1.durationSeconds } }
    private var pinnedSample: VoiceSample? { samples.first { $0.id == person.voiceSampleId } }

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
                Text(voiceHint)
            }

            Section(samples.isEmpty ? "Recordings" : "Recordings (\(samples.count) · \(totalSeconds.clockString))") {
                ForEach(samples) { sample in
                    SampleRow(
                        sample: sample,
                        isVoice: sample.id == person.voiceSampleId,
                        isPlaying: player.playingID == sample.id,
                        isLoading: loadingSampleID == sample.id
                    ) {
                        Task { await togglePlayback(sample) }
                    }
                    .swipeActions(edge: .leading) {
                        pinButton(for: sample).tint(.yellow)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) { Task { await delete(sample) } }
                    }
                    .contextMenu {
                        pinButton(for: sample)
                        Button("Delete", systemImage: "trash", role: .destructive) { Task { await delete(sample) } }
                    }
                }
            }

            if !library.generations.isEmpty {
                Section {
                    ForEach(library.generations) { generation in
                        GenerationRow(generation: generation, library: library)
                    }
                } header: {
                    Text("Generated clips (\(library.generations.count))")
                } footer: {
                    Text("Every clip is saved on your server. Tap the share button to send it or save it to Files.")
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
            SpeakSheet(person: person, library: library)
        }
        .onChange(of: library.errorMessage) {
            if let message = library.errorMessage, !showingSpeak {
                errorMessage = message
                library.errorMessage = nil
            }
        }
        .errorAlert($errorMessage)
    }

    private var voiceHint: String {
        if samples.isEmpty { return "Record at least one sample first." }
        if let pinnedSample {
            let label = pinnedSample.prompt.map { "“\($0.prefix(40))…”" } ?? "the free-speech recording"
            return "Voice: \(label) (\(pinnedSample.durationSeconds.clockString)). Swipe right on another recording to change it."
        }
        if totalSeconds < 10 {
            return "Ready, but more audio helps. Aim for 10–30 seconds in total."
        }
        return "Voice: automatic mix of the longest recordings. For better accuracy, swipe right on your best recording and choose Use as voice."
    }

    @ViewBuilder
    private func pinButton(for sample: VoiceSample) -> some View {
        if sample.id == person.voiceSampleId {
            Button("Stop using as voice", systemImage: "star.slash") { Task { await pin(nil) } }
        } else {
            Button("Use as voice", systemImage: "star.fill") { Task { await pin(sample.id) } }
        }
    }

    private func load() async {
        library.service = appState.service
        do {
            async let fetchedPerson = appState.service.getPerson(id: person.id)
            async let fetchedSamples = appState.service.listSamples(personID: person.id)
            (person, samples) = try await (fetchedPerson, fetchedSamples)
        } catch {
            errorMessage = error.localizedDescription
        }
        await library.load()
        hasLoaded = true
    }

    private func pin(_ sampleID: String?) async {
        do {
            person = try await appState.service.setVoiceSample(personID: person.id, sampleID: sampleID)
        } catch {
            errorMessage = error.localizedDescription
        }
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
            if person.voiceSampleId == sample.id { person.voiceSampleId = nil }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SampleRow: View {
    let sample: VoiceSample
    let isVoice: Bool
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
                .frame(maxWidth: .infinity, alignment: .leading)

                if isVoice {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                        .accessibilityLabel("Used as voice")
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityLabel(isPlaying ? "Stop recording" : "Play recording")
    }
}

#Preview {
    let state = AppState()
    return NavigationStack {
        PersonDetailView(
            person: Person(id: "1", name: "Asha Kumar", createdAt: .now, sampleCount: 0, totalSeconds: 0),
            service: state.service
        )
    }
    .environment(state)
}
