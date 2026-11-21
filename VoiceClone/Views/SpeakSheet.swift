import SwiftUI

/// Type text, generate it in the person's cloned voice, play it back and share it.
struct SpeakSheet: View {
    let person: Person

    private static let maxCharacters = 1000

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var player = AudioPlayer()
    @State private var text = ""
    @State private var expressiveness = 0.5
    @State private var isGenerating = false
    @State private var clips: [GeneratedClip] = []
    @State private var errorMessage: String?
    @FocusState private var editorFocused: Bool

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 120)
                        .focused($editorFocused)
                        .onChange(of: text) {
                            if text.count > Self.maxCharacters { text = String(text.prefix(Self.maxCharacters)) }
                        }
                } header: {
                    Text("What should \(person.name) say?")
                } footer: {
                    Text("\(text.count)/\(Self.maxCharacters)")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                Section {
                    VStack(alignment: .leading) {
                        Slider(value: $expressiveness, in: 0.25...1.5, step: 0.05) {
                            Text("Expressiveness")
                        } minimumValueLabel: {
                            Text("Calm").font(.caption)
                        } maximumValueLabel: {
                            Text("Lively").font(.caption)
                        }
                    }
                } header: {
                    Text("Expressiveness")
                }

                Section {
                    Button {
                        Task { await generate() }
                    } label: {
                        HStack {
                            Spacer()
                            if isGenerating {
                                ProgressView()
                                Text("Generating… this can take a few seconds")
                            } else {
                                Label("Generate and play", systemImage: "waveform")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(trimmedText.isEmpty || isGenerating)
                }

                if !clips.isEmpty {
                    Section("This session") {
                        ForEach(clips) { clip in
                            ClipRow(clip: clip, isPlaying: player.playingID == clip.id.uuidString) {
                                toggle(clip)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Speak as \(person.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide keyboard") { editorFocused = false }
                }
            }
            .onAppear { editorFocused = true }
            .onDisappear {
                player.stop()
                for clip in clips { try? FileManager.default.removeItem(at: clip.fileURL) }
            }
            .errorAlert($errorMessage)
        }
    }

    private func generate() async {
        editorFocused = false
        isGenerating = true
        defer { isGenerating = false }
        do {
            let spoken = trimmedText
            let data = try await appState.service.speak(personID: person.id, text: spoken, expressiveness: expressiveness)
            let clip = try GeneratedClip(text: spoken, audio: data, personName: person.name)
            clips.insert(clip, at: 0)
            try player.play(data, id: clip.id.uuidString)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func toggle(_ clip: GeneratedClip) {
        if player.playingID == clip.id.uuidString {
            player.stop()
            return
        }
        do {
            try player.play(clip.audio, id: clip.id.uuidString)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A generated clip, written to a temp file so it can be shared or saved to Files.
private struct GeneratedClip: Identifiable {
    let id = UUID()
    let text: String
    let audio: Data
    let fileURL: URL

    init(text: String, audio: Data, personName: String) throws {
        self.text = text
        self.audio = audio
        let words = text.split(separator: " ").prefix(4).joined(separator: " ")
        let safe = "\(personName) - \(words)".replacingOccurrences(of: "/", with: "-")
        let folder = FileManager.default.temporaryDirectory.appending(path: id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appending(path: "\(safe).wav")
        try audio.write(to: fileURL)
    }
}

private struct ClipRow: View {
    let clip: GeneratedClip
    let isPlaying: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                    .font(.title)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isPlaying ? "Stop" : "Play")

            Text(clip.text)
                .font(.subheadline)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            ShareLink(item: clip.fileURL) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Share or save")
        }
    }
}

#Preview {
    SpeakSheet(person: Person(id: "1", name: "Asha", createdAt: .now, sampleCount: 2, totalSeconds: 25))
        .environment(AppState())
}
