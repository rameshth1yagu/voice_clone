import CoreTransferable
import Foundation
import Observation
import UniformTypeIdentifiers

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

    /// Something ShareLink can hand to the share sheet (Messages, WhatsApp, Save to Files, AirDrop…).
    /// The audio is downloaded only when the person actually shares.
    func shareItem(for generation: Generation) -> SharedAudio {
        let words = generation.text.split(separator: " ").prefix(5).joined(separator: " ")
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let title = "\(personName) - \(words)".components(separatedBy: unsafe).joined()
        return SharedAudio(fileName: "\(title).wav", title: title) { [weak self] in
            guard let self else { throw CancellationError() }
            return try await self.audio(for: generation)
        }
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

/// A WAV file that is fetched lazily when shared.
struct SharedAudio: Transferable {
    let fileName: String
    let title: String
    let load: @Sendable () async throws -> Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .wav) { item in
            let data = try await item.load()
            let folder = FileManager.default.temporaryDirectory.appending(path: "share-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: item.fileName)
            try data.write(to: url)
            return SentTransferredFile(url)
        }
    }
}
