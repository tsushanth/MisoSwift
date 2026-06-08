//
//  MisoRecorder.swift
//  MisoSwift
//
//  Wraps AVAudioRecorder for the 15-second voice-clone prompt flow. Returns
//  the recorded audio as raw Data so it slots into MisoClient.cloneVoice()
//  without an intermediate file shuffle on the caller side.
//
//  Sample rate matches MisoSynthesisRequest.sampleRate default (24 kHz) so
//  the prompt audio is in the same domain as the model's output.
//

import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
final class MisoRecorder {

    enum State {
        case idle, recording, processing
    }

    private(set) var state: State = .idle
    private(set) var elapsed: TimeInterval = 0
    private(set) var meterLevel: Float = 0   // 0..1 normalized

    private let session = AVAudioSession.sharedInstance()
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var outputURL: URL?

    func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { granted in
                cont.resume(returning: granted)
            }
        }
    }

    func start() throws {
        guard state == .idle else { return }
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        try session.setActive(true)

        let url = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("miso_clone_\(Int(Date().timeIntervalSince1970)).wav")
        outputURL = url

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 24000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
        ]
        let rec = try AVAudioRecorder(url: url, settings: settings)
        rec.isMeteringEnabled = true
        rec.record()
        recorder = rec
        state = .recording
        elapsed = 0
        startTimer()
    }

    /// Stop recording and return the captured audio bytes. nil if nothing
    /// was recorded.
    func stop() -> Data? {
        guard let rec = recorder else { return nil }
        rec.stop()
        timer?.invalidate(); timer = nil
        state = .processing
        defer { state = .idle }
        guard let url = outputURL,
              let data = try? Data(contentsOf: url) else { return nil }
        return data
    }

    func cancel() {
        recorder?.stop()
        recorder?.deleteRecording()
        timer?.invalidate(); timer = nil
        state = .idle
        elapsed = 0
        meterLevel = 0
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let rec = recorder, rec.isRecording else { return }
        rec.updateMeters()
        elapsed = rec.currentTime
        // dBFS to 0..1 — average power lives in -160...0 dB; treat below -50 as silence
        let dB = max(-50.0, rec.averagePower(forChannel: 0))
        meterLevel = Float((dB + 50.0) / 50.0)
    }
}
