import Foundation
import Combine
import AVFoundation

/// Voice notes: record short AAC, encrypt as a file envelope (same sealed
/// envelope as text), queue store-and-forward. No live calls in the spike —
/// mesh bandwidth/delay kills real-time audio; voice notes work.
final class VoiceRecorder: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var seconds: Int = 0

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var fileURL: URL?
    static let maxSeconds = 30

    func start() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            guard granted, let self else { return }
            DispatchQueue.main.async { self.beginRecording() }
        }
    }

    private func beginRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default)
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("voice-\(UUID().uuidString).m4a")
            // Low bitrate mono: ~90 KB for 30 s, survives BLE chunking.
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 24000
            ]
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            fileURL = url
            seconds = 0
            isRecording = true
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.seconds += 1
                if self.seconds >= Self.maxSeconds { _ = self.stop() }
            }
        } catch {
            isRecording = false
        }
    }

    /// Stops and returns AAC data (nil if nothing recorded).
    func stop() -> Data? {
        timer?.invalidate()
        recorder?.stop()
        isRecording = false
        guard let url = fileURL else { return nil }
        defer {
            // Plaintext temp recording must not linger (FC-15).
            try? FileManager.default.removeItem(at: url)
            fileURL = nil
        }
        let data = try? Data(contentsOf: url)
        guard let data, data.count <= CryptoBox.maxVoiceBytes else { return nil }
        return data
    }
}

final class VoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playingID: UUID?
    private var player: AVAudioPlayer?

    func play(url: URL, id: UUID) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.play()
            playingID = id
        } catch {
            playingID = nil
        }
    }
}


extension VoicePlayer {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // Decrypted playback temp file deleted immediately after use.
        if let url = player.url { try? FileManager.default.removeItem(at: url) }
        playingID = nil
    }
}
