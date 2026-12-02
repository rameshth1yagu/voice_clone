import SwiftUI

/// Type text, tune the voice, generate it in the person's cloned voice. Every clip is saved on the
/// server and can be replayed, shared, or saved to Files.
struct SpeakSheet: View {
    let person: Person
    let library: ClipLibrary

    private static let maxCharacters = 1000

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var settings = SpeechSettings.default
    @State private var errorMessage: String?
    @FocusState private var editorFocused: Bool

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var settingsKey: String { "speechSettings.\(person.id)" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 110)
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
                    TuningSlider(
                        title: "Expressiveness", value: $settings.exaggeration, range: 0.25...1.5,
                        low: "Calm", high: "Lively",
                        hint: "Lower (0.3–0.4) usually sounds most like the real person."
                    )
                    TuningSlider(
                        title: "Pace", value: $settings.cfgWeight, range: 0...1,
                        low: "Natural", high: "Steady",
                        hint: "Try about 0.3 for fast talkers or for more natural timing."
                    )
                    TuningSlider(
                        title: "Randomness", value: $settings.temperature, range: 0.3...1.2,
                        low: "Consistent", high: "Varied",
                        hint: "0.6–0.7 keeps the voice steadier; higher can drift."
                    )
                } header: {
                    HStack {
                        Text("Tuning")
                        Spacer()
                        if settings != .default {
                            Button("Reset") { settings = .default }
                                .font(.footnote)
                                .textCase(nil)
                        }
                    }
                } footer: {
                    Text("Saved for \(person.name), so each person can have their own settings.")
                }

                Section {
                    Button {
                        editorFocused = false
                        Task { await library.generate(text: trimmedText, settings: settings) }
                    } label: {
                        HStack {
                            Spacer()
                            if library.isGenerating {
                                ProgressView()
                                Text("Generating… this can take a few seconds")
                            } else {
                                Label("Generate and play", systemImage: "waveform")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(trimmedText.isEmpty || library.isGenerating)
                }

                if !library.generations.isEmpty {
                    Section {
                        ForEach(library.generations) { generation in
                            GenerationRow(generation: generation, library: library)
                                .contextMenu {
                                    Button("Use this text again", systemImage: "arrow.uturn.up") {
                                        text = generation.text
                                    }
                                    Button("Use these settings", systemImage: "slider.horizontal.3") {
                                        settings = SpeechSettings(exaggeration: generation.exaggeration,
                                                                  cfgWeight: generation.cfgWeight,
                                                                  temperature: generation.temperature)
                                    }
                                }
                        }
                    } header: {
                        Text("Saved clips (\(library.generations.count))")
                    } footer: {
                        Text("Saved on your server. Swipe left to delete; touch and hold to reuse text or settings.")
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
            .onAppear {
                loadSettings()
                editorFocused = library.generations.isEmpty
            }
            .onChange(of: settings) { saveSettings() }
            .onChange(of: library.errorMessage) {
                if let message = library.errorMessage {
                    errorMessage = message
                    library.errorMessage = nil
                }
            }
            .onDisappear { library.player.stop() }
            .errorAlert($errorMessage)
        }
    }

    private func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let saved = try? JSONDecoder().decode(SpeechSettings.self, from: data) else { return }
        settings = saved
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
    }
}

private struct TuningSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let low: String
    let high: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(2)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: 0.05) {
                Text(title)
            } minimumValueLabel: {
                Text(low).font(.caption2)
            } maximumValueLabel: {
                Text(high).font(.caption2)
            }
            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    let state = AppState()
    let person = Person(id: "1", name: "Asha", createdAt: .now, sampleCount: 2, totalSeconds: 25)
    return SpeakSheet(person: person, library: ClipLibrary(person: person, service: state.service, player: AudioPlayer()))
}
