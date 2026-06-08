//
//  MisoClient.swift
//  MisoSwift
//
//  Proposed shape for an official iOS SDK around Miso One. Designed against
//  the public API surface from the Hugging Face model card and the misolabs.ai
//  blog post — when the official API ships, the only thing that should need to
//  change is `LiveMisoClient` (which doesn't exist yet — see `MockMisoClient`).
//
//  Two intentional design choices worth flagging:
//
//  1) `synthesize` returns an `AsyncThrowingStream<Data, Error>` of WAV frames
//     instead of a single Data. The model's 110 ms latency only matters if the
//     iOS layer streams audio frames as they arrive instead of waiting for the
//     full clip — `AVAudioEngine` + a `scheduleBuffer` consumer pairs cleanly
//     with this shape.
//
//  2) Voice cloning is a two-call flow (`cloneVoice` returns a server-side
//     `MisoVoice`, then `synthesize` takes a `voiceId`). Keeps the voice clip
//     out of every synthesis request and gives users a "saved voices" UI for
//     free — matches the Audexa / OpenVoice pattern that's already shipped in
//     production iOS apps.
//

import Foundation

public protocol MisoClient: AnyObject {

    /// Upload a short (8-30s) audio sample to register a cloned voice.
    /// Returns the persisted voice descriptor the server keeps.
    func cloneVoice(name: String, audioData: Data, contentType: String) async throws -> MisoVoice

    /// List voices the current user has cloned.
    func listVoices() async throws -> [MisoVoice]

    /// Delete a previously cloned voice.
    func deleteVoice(id: String) async throws

    /// Synthesize text in the chosen voice with optional emotion control.
    /// Streams WAV frames as they're produced so the iOS layer can start
    /// playback inside ~150 ms instead of waiting for the full clip.
    func synthesize(_ request: MisoSynthesisRequest) -> AsyncThrowingStream<Data, Error>

    /// Server health + model metadata. Surfaced in the demo's debug panel.
    func health() async throws -> MisoHealth
}
