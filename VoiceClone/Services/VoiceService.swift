import Foundation

/// Everything the app needs from the voice server. See docs/API.md for the HTTP contract.
protocol VoiceService {
    func checkHealth() async throws -> ServerHealth

    func listPeople() async throws -> [Person]
    func getPerson(id: String) async throws -> Person
    func addPerson(name: String, consentGiven: Bool) async throws -> Person
    func deletePerson(id: String) async throws
    /// Pins one recording as the person's voice; nil goes back to the automatic mix.
    func setVoiceSample(personID: String, sampleID: String?) async throws -> Person

    func listSamples(personID: String) async throws -> [VoiceSample]
    func uploadSample(personID: String, audioFile: URL, prompt: String?) async throws -> VoiceSample
    func sampleAudio(personID: String, sampleID: String) async throws -> Data
    func deleteSample(personID: String, sampleID: String) async throws

    /// Generates `text` in the person's cloned voice. The server saves the clip and returns its record;
    /// fetch the audio with `generationAudio`.
    func speak(personID: String, text: String, settings: SpeechSettings) async throws -> Generation
    func listGenerations(personID: String) async throws -> [Generation]
    func generationAudio(personID: String, generationID: String) async throws -> Data
    func deleteGeneration(personID: String, generationID: String) async throws
}

enum VoiceServiceError: LocalizedError {
    case notConfigured
    case unreachable(host: String, reason: String)
    case server(status: Int, message: String)
    case badResponse
    case notAvailableInDemo

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Set your server address in Settings."
        case let .unreachable(host, reason):
            "Can't reach the server at \(host). Check that it's running and that this phone is on the same Wi-Fi. If iOS just asked for Local Network access, allow it and try again.\n\n(\(reason))"
        case .server(401, _):
            "The server rejected the access key. Check it in Settings."
        case let .server(status, message):
            "Server error \(status): \(message)"
        case .badResponse:
            "The server sent a reply the app didn't understand."
        case .notAvailableInDemo:
            "Demo mode can't clone voices. Turn off Demo mode in Settings and connect to your server."
        }
    }
}
