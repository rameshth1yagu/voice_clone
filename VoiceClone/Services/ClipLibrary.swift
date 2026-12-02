import AVFoundation
import Foundation
import Observation

/// One person's generated clips, all stored on the server. Shared by the person screen and the Speak
/// screen so both stay in sync, and uses the same player so only one thing plays at a time.
@MainActor
@Observable
final class ClipLibrary {
    let personID: String
    let personName: String
    let player: AudioPlayer

    private(set) var generations: [Generation] = []
    private(set) var loadingID: String?
    private(set) var isGenerating = false
    var errorMessage: String?

    @ObservationIgnored var service: VoiceService
    @ObservationIgnored private var cache: [String: Data] = [:]

    init(person: Person, service: VoiceService, player: AudioPlayer) {
        personID = person.id
        personName = person.name
        self.service = service
        self.player = player
    }

    func load() async {
        do {
            generations = try await service.listGenerations(personID: personID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Generates, saves (server side), and plays the new clip.
    func generate(text: String, settings: SpeechSettings) async {
        isGenerating = true
        defer { isGenerating = false }
        do {
            let generation = try await service.speak(personID: personID, text: text, settings: settings)
            let data = try await service.generationAudio(personID: personID, generationID: generation.id)
            cache[generation.id] = data
            generations.insert(generation, at: 0)
            try player.play(data, id: generation.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePlayback(_ generation: Generation) async {
        if player.playingID == generation.id {
            player.stop()
            return
        }
        do {
            try player.play(try await audio(for: generation), id: generation.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ generation: Generation) async {
        if player.playingID == generation.id { player.stop() }
        do {
            try await service.deleteGeneration(personID: personID, generationID: generation.id)
            generations.removeAll { $0.id == generation.id }
            cache[generation.id] = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Downloads the clip and converts it to an M4A (AAC) file for sharing. WhatsApp and many other
    /// apps refuse WAV attachments, but every app accepts M4A. Conversion happens on the phone.
    func prepareShareFile(for generation: Generation) async throws -> URL {
        let data = try await audio(for: generation)
        let words = generation.text.split(separator: " ").prefix(5).joined(separator: " ")
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let title = "\(personName) - \(words)".components(separatedBy: unsafe).joined()

        let folder = FileManager.default.temporaryDirectory.appending(path: "share-\(generation.id)")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wavURL = folder.appending(path: "source.wav")
        let m4aURL = folder.appending(path: "\(title).m4a")
        try data.write(to: wavURL)
        try await AudioConverter.toM4A(from: wavURL, to: m4aURL)
        try? FileManager.default.removeItem(at: wavURL)
        return m4aURL
    }

    private func audio(for generation: Generation) async throws -> Data {
        if let cached = cache[generation.id] { return cached }
        loadingID = generation.id
        defer { loadingID = nil }
        let data = try await service.generationAudio(personID: personID, generationID: generation.id)
        cache[generation.id] = data
        return data
    }
}

enum AudioConverter {
    enum ConversionError: LocalizedError {
        case failed(String)
        var errorDescription: String? {
            switch self { case let .failed(reason): "Couldn't prepare the audio for sharing. \(reason)" }
        }
    }

    static func toM4A(from source: URL, to destination: URL) async throws {
        let asset = AVURLAsset(url: source)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ConversionError.failed("Export isn't available.")
        }
        session.outputURL = destination
        session.outputFileType = .m4a
        await withCheckedContinuation { continuation in
            session.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else {
            throw ConversionError.failed(session.error?.localizedDescription ?? "Unknown error.")
        }
    }
}
