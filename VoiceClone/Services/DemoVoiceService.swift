import AVFoundation
import Foundation

/// In-memory stand-in for the server so the app can be tried without it.
/// Nothing is saved; everything is lost when the app quits. Voice generation isn't available.
actor DemoVoiceService: VoiceService {
    private var people: [Person] = []
    private var samples: [String: [VoiceSample]] = [:] // personID -> samples
    private var audio: [String: Data] = [:]           // sampleID -> WAV data

    func checkHealth() async throws -> ServerHealth {
        ServerHealth(status: "ok", model: "demo (no cloning)", device: "this iPhone", modelLoaded: false)
    }

    func listPeople() async throws -> [Person] { people }

    func addPerson(name: String, consentGiven: Bool) async throws -> Person {
        let person = Person(id: UUID().uuidString, name: name, createdAt: .now, sampleCount: 0, totalSeconds: 0)
        people.append(person)
        return person
    }

    func getPerson(id: String) async throws -> Person {
        guard let person = people.first(where: { $0.id == id }) else {
            throw VoiceServiceError.server(status: 404, message: "Person not found")
        }
        return person
    }

    func setVoiceSample(personID: String, sampleID: String?) async throws -> Person {
        guard let index = people.firstIndex(where: { $0.id == personID }) else {
            throw VoiceServiceError.server(status: 404, message: "Person not found")
        }
        people[index].voiceSampleId = sampleID
        return people[index]
    }

    func deletePerson(id: String) async throws {
        people.removeAll { $0.id == id }
        for sample in samples[id] ?? [] { audio[sample.id] = nil }
        samples[id] = nil
    }

    func listSamples(personID: String) async throws -> [VoiceSample] {
        (samples[personID] ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    func uploadSample(personID: String, audioFile: URL, prompt: String?) async throws -> VoiceSample {
        let data = try Data(contentsOf: audioFile)
        let duration = (try? AVAudioPlayer(data: data).duration) ?? 0
        let sample = VoiceSample(id: UUID().uuidString, personId: personID, prompt: prompt,
                                 durationSeconds: duration, createdAt: .now)
        samples[personID, default: []].append(sample)
        audio[sample.id] = data
        refreshStats(personID)
        return sample
    }

    func sampleAudio(personID: String, sampleID: String) async throws -> Data {
        guard let data = audio[sampleID] else { throw VoiceServiceError.server(status: 404, message: "Not found") }
        return data
    }

    func deleteSample(personID: String, sampleID: String) async throws {
        samples[personID]?.removeAll { $0.id == sampleID }
        audio[sampleID] = nil
        if let index = people.firstIndex(where: { $0.id == personID }), people[index].voiceSampleId == sampleID {
            people[index].voiceSampleId = nil
        }
        refreshStats(personID)
    }

    func speak(personID: String, text: String, settings: SpeechSettings) async throws -> Generation {
        throw VoiceServiceError.notAvailableInDemo
    }

    func listGenerations(personID: String) async throws -> [Generation] { [] }

    func generationAudio(personID: String, generationID: String) async throws -> Data {
        throw VoiceServiceError.notAvailableInDemo
    }

    func deleteGeneration(personID: String, generationID: String) async throws {}

    private func refreshStats(_ personID: String) {
        guard let index = people.firstIndex(where: { $0.id == personID }) else { return }
        let list = samples[personID] ?? []
        people[index].sampleCount = list.count
        people[index].totalSeconds = list.reduce(0) { $0 + $1.durationSeconds }
    }
}
