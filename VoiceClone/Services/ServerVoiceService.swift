import Foundation

/// Talks to the local voice server over plain HTTP on the home network.
final class ServerVoiceService: VoiceService {
    private let baseURL: URL?
    private let apiKey: String
    private let session: URLSession

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }()

    init(baseURL: URL?, apiKey: String) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        let config = URLSessionConfiguration.ephemeral // no disk cache of audio
        config.timeoutIntervalForRequest = 180         // generation can take a while
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    deinit { session.invalidateAndCancel() }

    // MARK: VoiceService

    func checkHealth() async throws -> ServerHealth {
        try await decode(send(request("health")))
    }

    func listPeople() async throws -> [Person] {
        try await decode(send(request("people")))
    }

    func addPerson(name: String, consentGiven: Bool) async throws -> Person {
        struct Body: Encodable { let name: String; let consentGiven: Bool }
        var req = try request("people", method: "POST")
        try setJSON(Body(name: name, consentGiven: consentGiven), on: &req)
        return try await decode(send(req))
    }

    func getPerson(id: String) async throws -> Person {
        try await decode(send(request("people/\(id)")))
    }

    func deletePerson(id: String) async throws {
        _ = try await send(request("people/\(id)", method: "DELETE"))
    }

    func setVoiceSample(personID: String, sampleID: String?) async throws -> Person {
        struct Body: Encodable {
            let sampleId: String?
            // Encode null explicitly so the server clears the pin.
            func encode(to encoder: Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(sampleId, forKey: .sampleId)
            }
            enum CodingKeys: String, CodingKey { case sampleId }
        }
        var req = try request("people/\(personID)/voice", method: "PUT")
        try setJSON(Body(sampleId: sampleID), on: &req)
        return try await decode(send(req))
    }

    func listSamples(personID: String) async throws -> [VoiceSample] {
        try await decode(send(request("people/\(personID)/samples")))
    }

    func uploadSample(personID: String, audioFile: URL, prompt: String?) async throws -> VoiceSample {
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = try request("people/\(personID)/samples", method: "POST")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        if let prompt {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"prompt\"\r\n\r\n")
            append("\(prompt)\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"audio\"; filename=\"sample.wav\"\r\n")
        append("Content-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: audioFile))
        append("\r\n--\(boundary)--\r\n")
        req.httpBody = body

        return try await decode(send(req))
    }

    func sampleAudio(personID: String, sampleID: String) async throws -> Data {
        try await send(request("people/\(personID)/samples/\(sampleID)/audio"))
    }

    func deleteSample(personID: String, sampleID: String) async throws {
        _ = try await send(request("people/\(personID)/samples/\(sampleID)", method: "DELETE"))
    }

    func speak(personID: String, text: String, settings: SpeechSettings) async throws -> Generation {
        struct Body: Encodable { let text: String; let exaggeration: Double; let cfgWeight: Double; let temperature: Double }
        var req = try request("people/\(personID)/speak", method: "POST")
        try setJSON(Body(text: text, exaggeration: settings.exaggeration,
                         cfgWeight: settings.cfgWeight, temperature: settings.temperature), on: &req)
        return try await decode(send(req))
    }

    func listGenerations(personID: String) async throws -> [Generation] {
        try await decode(send(request("people/\(personID)/generations")))
    }

    func generationAudio(personID: String, generationID: String) async throws -> Data {
        try await send(request("people/\(personID)/generations/\(generationID)/audio"))
    }

    func deleteGeneration(personID: String, generationID: String) async throws {
        _ = try await send(request("people/\(personID)/generations/\(generationID)", method: "DELETE"))
    }

    // MARK: Helpers

    private func request(_ path: String, method: String = "GET") throws -> URLRequest {
        guard let baseURL else { throw VoiceServiceError.notConfigured }
        var req = URLRequest(url: baseURL.appending(path: path))
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        return req
    }

    private func setJSON<T: Encodable>(_ value: T, on req: inout URLRequest) throws {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try Self.encoder.encode(value)
    }

    private func send(_ req: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw VoiceServiceError.unreachable(
                host: baseURL?.host() ?? "?",
                reason: error.localizedDescription
            )
        }
        guard let http = response as? HTTPURLResponse else { throw VoiceServiceError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            struct ErrorBody: Decodable { let detail: String }
            let detail = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.detail
            throw VoiceServiceError.server(
                status: http.statusCode,
                message: detail ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            )
        }
        return data
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch {
            throw VoiceServiceError.badResponse
        }
    }
}
