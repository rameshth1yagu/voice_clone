import AVFoundation
import Observation

enum AudioSession {
    /// One category that works for both recording and loud playback.
    static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
    }
}

enum RecorderError: LocalizedError {
    case permissionDenied
    case couldNotStart

    var errorDescription: String? {
        switch self {
        case .permissionDenied: "Microphone access is off. Turn it on in Settings › Privacy & Security › Microphone › Voice Clone."
        case .couldNotStart: "The microphone couldn't start recording. Try again."
        }
    }
}

/// Records a mono 16-bit WAV file to a temporary location, with a live level meter.
@MainActor
@Observable
final class AudioRecorder {
    static let maxDuration: TimeInterval = 30

    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    /// 0...1, for the level meter.
    private(set) var level: Float = 0
    /// The finished recording, once `stop()` has been called.
    private(set) var fileURL: URL?

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?

    func start() async throws {
        discard()
        guard await AVAudioApplication.requestRecordPermission() else { throw RecorderError.permissionDenied }
        try AudioSession.activate()

        let url = FileManager.default.temporaryDirectory.appending(path: "sample-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.record() else { throw RecorderError.couldNotStart }

        self.recorder = recorder
        isRecording = true
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        guard let recorder, isRecording else { return }
        elapsed = recorder.currentTime
        recorder.stop()
        timer?.invalidate()
        timer = nil
        isRecording = false
        level = 0
        fileURL = recorder.url
        self.recorder = nil
    }

    /// Stops if needed and deletes the temporary file.
    func discard() {
        if isRecording { stop() }
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        fileURL = nil
        elapsed = 0
    }

    private func tick() {
        guard let recorder else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        let decibels = recorder.averagePower(forChannel: 0) // -160...0
        level = max(0, min(1, (decibels + 50) / 50))
        if elapsed >= Self.maxDuration { stop() }
    }
}
