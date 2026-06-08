//
//  MockMisoClient.swift
//  MisoSwift
//
//  In-memory implementation of MisoClient. Until the official Miso API ships,
//  this is what the demo runs against — voice clones are persisted to disk in
//  the app's container, synthesis returns a generated sine sweep modulated by
//  the emotion sliders so the streaming + playback wiring is end-to-end
//  testable without a real 8B model running anywhere.
//
//  Treat this file as the "spec doc" for what the real LiveMisoClient needs
//  to do. Every async method here maps 1:1 to a future HTTP endpoint:
//
//    cloneVoice  -> POST /v1/voices              (multipart audio + name)
//    listVoices  -> GET  /v1/voices
//    deleteVoice -> DELETE /v1/voices/:id
//    synthesize  -> POST /v1/synthesize          (server-sent events of WAV frames)
//    health      -> GET  /v1/health
//

import Foundation

@MainActor
public final class MockMisoClient: MisoClient {

    private let storageURL: URL
    private var voices: [MisoVoice]

    public init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.storageURL = docs.appendingPathComponent("miso_voices.json")
        self.voices = Self.loadVoices(from: storageURL)
    }

    // MARK: - Voices

    public func cloneVoice(name: String, audioData: Data, contentType: String) async throws -> MisoVoice {
        // Simulated upload + analysis. Real call would be a multipart POST.
        try await Task.sleep(nanoseconds: 1_200_000_000)

        let id = "voice_" + UUID().uuidString.prefix(8).lowercased()
        let path = storageURL.deletingLastPathComponent().appendingPathComponent("\(id)_sample.wav")
        try? audioData.write(to: path)

        let voice = MisoVoice(
            id: id,
            name: name,
            createdAt: Date(),
            durationSec: estimateDuration(of: audioData, contentType: contentType),
            sampleAudioURL: path
        )
        voices.insert(voice, at: 0)
        persistVoices()
        return voice
    }

    public func listVoices() async throws -> [MisoVoice] {
        voices
    }

    public func deleteVoice(id: String) async throws {
        if let v = voices.first(where: { $0.id == id }),
           let url = v.sampleAudioURL {
            try? FileManager.default.removeItem(at: url)
        }
        voices.removeAll { $0.id == id }
        persistVoices()
    }

    // MARK: - Synthesis

    public func synthesize(_ request: MisoSynthesisRequest) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                guard voices.contains(where: { $0.id == request.voiceId }) else {
                    continuation.finish(throwing: MisoError.voiceNotFound(request.voiceId))
                    return
                }

                // Simulate the 110 ms first-frame latency Miso advertises.
                try? await Task.sleep(nanoseconds: 110_000_000)

                // Generate ~one second of audio per word of text, streamed in
                // 200 ms chunks so the consumer can prove streaming playback.
                let totalSeconds = max(1.5, Double(request.text.split(separator: " ").count) * 0.4)
                let chunkSec = 0.2
                let chunkCount = max(1, Int(ceil(totalSeconds / chunkSec)))

                for i in 0..<chunkCount {
                    if Task.isCancelled { continuation.finish(); return }
                    let chunk = Self.generatePCMChunk(
                        durationSec: chunkSec,
                        sampleRate: request.sampleRate,
                        emotion: request.emotion,
                        chunkIndex: i,
                        chunkTotal: chunkCount
                    )
                    continuation.yield(chunk)
                    try? await Task.sleep(nanoseconds: UInt64(chunkSec * 0.6 * 1_000_000_000))
                }
                continuation.finish()
            }
        }
    }

    public func health() async throws -> MisoHealth {
        MisoHealth(modelId: "miso-tts-8b (mock)", p50LatencyMs: 110, watermarkEnabled: true)
    }

    // MARK: - Persistence

    private func persistVoices() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(voices) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }

    private static func loadVoices(from url: URL) -> [MisoVoice] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([MisoVoice].self, from: data)) ?? []
    }

    private func estimateDuration(of data: Data, contentType: String) -> Double {
        // Rough estimate; real impl would parse WAV/M4A header.
        // 16-bit 24kHz mono = 48000 bytes/sec.
        max(1.0, Double(data.count) / 48000.0)
    }

    // MARK: - Mock audio generation

    /// Generates a raw 16-bit PCM chunk modulated by emotion params so the
    /// arousal/valence/pace/emphasis sliders demonstrably change the output.
    /// Not musical — just a tone sweep — but proves the streaming pipeline.
    private static func generatePCMChunk(durationSec: Double, sampleRate: Int,
                                         emotion: MisoEmotion,
                                         chunkIndex: Int, chunkTotal: Int) -> Data {
        let frameCount = Int(durationSec * Double(sampleRate))
        var samples = [Int16](repeating: 0, count: frameCount)
        let baseFreq = 110.0 + emotion.valence * 220.0        // valence shifts pitch up
        let vibrato = 4.0 + emotion.emphasis * 8.0            // emphasis adds vibrato
        let amp = 0.15 + emotion.arousal * 0.45                // arousal -> loudness
        let progress = Double(chunkIndex) / Double(max(chunkTotal - 1, 1))
        let glide = 1.0 + 0.4 * sin(progress * .pi * 2 * emotion.pace)
        let f = baseFreq * glide

        for i in 0..<frameCount {
            let t = Double(i) / Double(sampleRate)
            let modulated = sin(2.0 * .pi * f * t + sin(2.0 * .pi * vibrato * t) * 0.3)
            samples[i] = Int16(amp * 32000 * modulated)
        }
        return samples.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
