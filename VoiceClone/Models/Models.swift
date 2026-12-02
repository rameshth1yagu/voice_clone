import Foundation

/// A person whose voice is being collected. The server is the source of truth.
struct Person: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var createdAt: Date
    var sampleCount: Int
    var totalSeconds: Double
    /// The recording pinned as this person's voice, or nil for the automatic mix.
    var voiceSampleId: String? = nil
    var generationCount: Int? = nil

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    var canSpeak: Bool { sampleCount > 0 }
}

/// One recorded voice sample belonging to a person.
struct VoiceSample: Identifiable, Codable, Hashable {
    let id: String
    let personId: String
    var prompt: String?
    var durationSeconds: Double
    var createdAt: Date
}

/// A clip generated in a person's cloned voice. Every one is saved on the server.
struct Generation: Identifiable, Codable, Hashable {
    let id: String
    let personId: String
    var text: String
    var exaggeration: Double
    var cfgWeight: Double
    var temperature: Double
    var durationSeconds: Double
    var createdAt: Date
}

/// Knobs for generation. See the Speak screen for what each one does.
struct SpeechSettings: Codable, Equatable {
    var exaggeration = 0.5   // Expressiveness
    var cfgWeight = 0.5      // Pace guidance
    var temperature = 0.8    // Randomness

    static let `default` = SpeechSettings()
}

/// Reply from `GET /health`.
struct ServerHealth: Codable {
    var status: String
    var model: String?
    var device: String?
    var modelLoaded: Bool?
}

extension TimeInterval {
    /// "0:07", "1:23"
    var clockString: String {
        Duration.seconds(self).formatted(.time(pattern: .minuteSecond))
    }
}
