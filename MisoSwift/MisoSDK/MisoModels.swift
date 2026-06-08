//
//  MisoModels.swift
//  MisoSwift
//
//  Codable models matching what the future official Miso API is likely to
//  expose. Names follow the conventions used in the misolabs.ai blog +
//  the MisoTTS Hugging Face model card.
//

import Foundation

public struct MisoVoice: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let createdAt: Date
    public let durationSec: Double
    public let sampleAudioURL: URL?

    public init(id: String, name: String, createdAt: Date, durationSec: Double, sampleAudioURL: URL?) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.durationSec = durationSec
        self.sampleAudioURL = sampleAudioURL
    }
}

/// Miso One markets itself on emotive control — these knobs are the iOS
/// shape that maps to the model's expression conditioning. The official API
/// will likely converge on something similar.
public struct MisoEmotion: Codable, Hashable, Sendable {
    public var arousal: Double   // 0 calm ... 1 energetic
    public var valence: Double   // 0 sad ... 1 happy
    public var pace: Double      // 0.7 ... 1.3 (1.0 = natural)
    public var emphasis: Double  // 0 monotone ... 1 dramatic

    public static let neutral = MisoEmotion(arousal: 0.5, valence: 0.5, pace: 1.0, emphasis: 0.4)

    public init(arousal: Double, valence: Double, pace: Double, emphasis: Double) {
        self.arousal = arousal
        self.valence = valence
        self.pace = pace
        self.emphasis = emphasis
    }
}

public struct MisoSynthesisRequest: Codable, Hashable, Sendable {
    public let text: String
    public let voiceId: String
    public var emotion: MisoEmotion
    public var sampleRate: Int
    /// Pass-through for Miso's RVQ "expressivity" hint — kept here so we don't
    /// need to bump the request schema when the model exposes more knobs.
    public var experimental: [String: String]

    public init(text: String, voiceId: String, emotion: MisoEmotion = .neutral,
                sampleRate: Int = 24000, experimental: [String: String] = [:]) {
        self.text = text
        self.voiceId = voiceId
        self.emotion = emotion
        self.sampleRate = sampleRate
        self.experimental = experimental
    }
}

public struct MisoHealth: Codable, Sendable {
    public let modelId: String      // "miso-tts-8b"
    public let p50LatencyMs: Int
    public let watermarkEnabled: Bool

    public init(modelId: String, p50LatencyMs: Int, watermarkEnabled: Bool) {
        self.modelId = modelId
        self.p50LatencyMs = p50LatencyMs
        self.watermarkEnabled = watermarkEnabled
    }
}

public enum MisoError: LocalizedError {
    case notImplemented
    case voiceNotFound(String)
    case rateLimited(retryAfterSec: Int)
    case network(URLError)
    case server(status: Int, message: String?)

    public var errorDescription: String? {
        switch self {
        case .notImplemented: return "Not implemented yet"
        case .voiceNotFound(let id): return "Voice \(id) not found"
        case .rateLimited(let s): return "Rate limited, retry in \(s)s"
        case .network(let e): return e.localizedDescription
        case .server(let status, let msg): return "Server \(status): \(msg ?? "")"
        }
    }
}
