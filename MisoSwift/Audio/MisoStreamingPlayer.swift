//
//  MisoStreamingPlayer.swift
//  MisoSwift
//
//  AVAudioEngine consumer for the AsyncThrowingStream<Data, Error> returned
//  by MisoClient.synthesize. Schedules each incoming PCM chunk on a player
//  node so playback can start ~150 ms after the first frame arrives — this
//  is what makes Miso's 110 ms latency claim feel like 110 ms on iOS,
//  instead of "buffer it all, then play" pattern that bulk-downloads kill.
//
//  Same general pattern as Audexa's live-radio chunk consumer.
//

import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
final class MisoStreamingPlayer {

    enum State: Equatable {
        case idle, buffering, playing, finished, failed(String)
    }

    private(set) var state: State = .idle
    private(set) var bytesReceived: Int = 0
    private(set) var firstFrameLatencyMs: Int?

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private var streamTask: Task<Void, Never>?
    private var firstFrameAt: Date?
    private var streamStartedAt: Date?

    init() {
        engine.attach(playerNode)
    }

    func play(stream: AsyncThrowingStream<Data, Error>, sampleRate: Int) {
        cancel()
        state = .buffering
        bytesReceived = 0
        firstFrameLatencyMs = nil
        streamStartedAt = Date()
        firstFrameAt = nil

        // Mock client emits raw 16-bit PCM little-endian mono. Convert each
        // chunk to AVAudioPCMBuffer (float32) on the way in.
        let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                      sampleRate: Double(sampleRate),
                                      channels: 1, interleaved: false)
        format = outFormat

        guard let outFormat else {
            state = .failed("Failed to build output format")
            return
        }
        engine.connect(playerNode, to: engine.mainMixerNode, format: outFormat)
        do {
            try engine.start()
        } catch {
            state = .failed("Engine start failed: \(error.localizedDescription)")
            return
        }
        playerNode.play()

        streamTask = Task { [weak self] in
            do {
                for try await chunk in stream {
                    if Task.isCancelled { return }
                    await self?.handle(chunk: chunk, format: outFormat)
                }
                await MainActor.run { self?.state = .finished }
            } catch {
                await MainActor.run { self?.state = .failed(error.localizedDescription) }
            }
        }
    }

    func cancel() {
        streamTask?.cancel()
        streamTask = nil
        playerNode.stop()
        engine.stop()
        state = .idle
    }

    private func handle(chunk: Data, format: AVAudioFormat) async {
        bytesReceived += chunk.count
        if firstFrameAt == nil, let start = streamStartedAt {
            firstFrameAt = Date()
            firstFrameLatencyMs = Int(Date().timeIntervalSince(start) * 1000)
            state = .playing
        }
        guard let buffer = pcmBuffer(from: chunk, format: format) else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            playerNode.scheduleBuffer(buffer) { cont.resume() }
        }
    }

    /// Decode raw 16-bit signed PCM little-endian into the engine's float32 format.
    private func pcmBuffer(from data: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frameCount = data.count / MemoryLayout<Int16>.size
        guard frameCount > 0 else { return nil }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)

        data.withUnsafeBytes { raw in
            let ints = raw.bindMemory(to: Int16.self)
            let floats = buffer.floatChannelData!.pointee
            for i in 0..<frameCount {
                floats[i] = Float(ints[i]) / Float(Int16.max)
            }
        }
        return buffer
    }
}
