import SwiftUI

/// Shows a sentence to read, records it, lets you listen back, then uploads it.
struct RecordSampleSheet: View {
    let person: Person
    let onSaved: () -> Void

    private static let minimumSeconds: TimeInterval = 3

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var recorder = AudioRecorder()
    @State private var player = AudioPlayer()
    @State private var prompt = RecordingPrompts.random()
    @State private var useOwnWords = false
    @State private var isUploading = false
    @State private var errorMessage: String?

    private var hasRecording: Bool { recorder.fileURL != nil }
    private var tooShort: Bool { recorder.elapsed < Self.minimumSeconds }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                promptCard

                Spacer(minLength: 0)

                Text(recorder.elapsed.clockString)
                    .font(.system(size: 56, weight: .light, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())

                LevelMeter(level: recorder.level)

                Text(statusText)
                    .font(.footnote)
                    .foregroundStyle(hasRecording && tooShort ? .red : .secondary)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 0)

                controls
            }
            .padding()
            .navigationTitle("Record \(person.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isUploading)
                }
            }
            .interactiveDismissDisabled(recorder.isRecording || isUploading)
            .onDisappear {
                player.stop()
                recorder.discard()
            }
            .errorAlert($errorMessage)
        }
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("What to say", selection: $useOwnWords) {
                Text("Read a sentence").tag(false)
                Text("Own words").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(recorder.isRecording || hasRecording)

            if useOwnWords {
                Text("Ask \(person.name) to talk naturally about anything for 10–20 seconds.")
                    .font(.title3)
            } else {
                Text("Ask \(person.name) to read:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(prompt)
                    .font(.title3.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    prompt = RecordingPrompts.random(excluding: prompt)
                } label: {
                    Label("Different sentence", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline)
                }
                .disabled(recorder.isRecording || hasRecording)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
    }

    private var statusText: String {
        if recorder.isRecording {
            return "Recording… hold the phone about 20 cm away in a quiet room. Stops automatically at \(AudioRecorder.maxDuration.clockString)."
        }
        if hasRecording {
            return tooShort
                ? "That's too short. Record at least \(Int(Self.minimumSeconds)) seconds."
                : "Listen back, then save or record again."
        }
        return "Tap the red button to start."
    }

    @ViewBuilder
    private var controls: some View {
        if hasRecording {
            HStack(spacing: 16) {
                Button {
                    player.stop()
                    recorder.discard()
                } label: {
                    Label("Again", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    togglePreview()
                } label: {
                    Label(player.playingID == nil ? "Listen" : "Stop",
                          systemImage: player.playingID == nil ? "play.fill" : "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await upload() }
                } label: {
                    Group {
                        if isUploading { ProgressView() } else { Label("Save", systemImage: "checkmark") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(tooShort || isUploading)
            }
            .controlSize(.large)
            .disabled(isUploading)
        } else {
            Button {
                Task { await toggleRecording() }
            } label: {
                ZStack {
                    Circle().stroke(.red.opacity(0.35), lineWidth: 6).frame(width: 88, height: 88)
                    if recorder.isRecording {
                        RoundedRectangle(cornerRadius: 8).fill(.red).frame(width: 34, height: 34)
                    } else {
                        Circle().fill(.red).frame(width: 70, height: 70)
                    }
                }
            }
            .accessibilityLabel(recorder.isRecording ? "Stop recording" : "Start recording")
        }
    }

    private func toggleRecording() async {
        if recorder.isRecording {
            recorder.stop()
            return
        }
        do {
            try await recorder.start()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func togglePreview() {
        if player.playingID != nil {
            player.stop()
            return
        }
        guard let url = recorder.fileURL else { return }
        do {
            try player.play(Data(contentsOf: url), id: "preview")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func upload() async {
        guard let url = recorder.fileURL else { return }
        player.stop()
        isUploading = true
        defer { isUploading = false }
        do {
            _ = try await appState.service.uploadSample(
                personID: person.id,
                audioFile: url,
                prompt: useOwnWords ? nil : prompt
            )
            recorder.discard()
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    RecordSampleSheet(person: Person(id: "1", name: "Asha", createdAt: .now, sampleCount: 0, totalSeconds: 0)) {}
        .environment(AppState())
}
