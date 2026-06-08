# MisoSwift

<p align="center">
  <img src="docs/demo.gif" alt="MisoSwift demo" width="280" />
</p>

A draft iOS SDK shape for [Miso Labs](https://www.misolabs.ai/blog/miso-tts-8b)'
[Miso One](https://miso-one.com) emotive TTS model, plus a SwiftUI demo
app that exercises every endpoint end-to-end against a mock backend.

The intent: when Miso's official API ships, the only thing that should need
to change is one file (`LiveMisoClient`). The protocol, the streaming
playback layer, the voice-clone UX, the emotion knobs — all reusable.

## Why this exists

The Miso One blog post says **"API access coming soon"** but doesn't show
what consuming the model from an app looks like. Meanwhile the model's
selling points — 110 ms latency, one-shot voice cloning, emotive control —
only land if the iOS layer is built for them: streaming playback (not
buffer-then-play), recording flows that hand off cleanly to cloning, and
UI controls that surface emotion as something users feel in real time.

This repo is a working proof of that layer, in ~600 lines of Swift, built
against a mock client that you can swap for the real HTTP one in a single
file when the API lands.

## What's in the box

### [`MisoClient` protocol](MisoSwift/MisoSDK/MisoClient.swift)
The five methods a real Miso iOS SDK probably needs:
- `cloneVoice(name:audioData:contentType:)` → `MisoVoice`
- `listVoices()` / `deleteVoice(id:)`
- `synthesize(_:)` → **`AsyncThrowingStream<Data, Error>`** of WAV frames
- `health()` for the model metadata + debug panel

The `AsyncThrowingStream` shape is deliberate: Miso's 110 ms latency claim
only materializes if the iOS audio engine consumes the stream as frames
arrive, not after the full clip downloads. Pairs cleanly with
`AVAudioEngine.scheduleBuffer`.

### [Models](MisoSwift/MisoSDK/MisoModels.swift)
- `MisoVoice` — server-side voice descriptor with sample audio URL
- `MisoEmotion` — four-axis control (`arousal`, `valence`, `pace`, `emphasis`)
  that maps to Miso's expression conditioning
- `MisoSynthesisRequest` — text + voice + emotion + sample rate, with an
  `experimental: [String: String]` escape hatch so the request shape doesn't
  need to change when the model exposes new knobs
- `MisoError` — typed error cases for SDK consumers

### [`MockMisoClient`](MisoSwift/MisoSDK/MockMisoClient.swift)
In-memory implementation that:
- Persists cloned voices to `Documents/miso_voices.json` so they survive relaunch
- Simulates the 110 ms first-frame latency
- Generates a sine-sweep tone modulated by the emotion sliders so playback
  audibly responds to UI changes even without the real 8B model

Treat this file as the **spec doc** for what `LiveMisoClient` needs to do —
every method maps 1:1 to a future HTTP endpoint, marked in comments.

### [`MisoRecorder`](MisoSwift/Audio/MisoRecorder.swift)
`AVAudioRecorder` wrapper that captures the 15-second clone prompt at 24 kHz
mono 16-bit — same domain as the model's output, so the prompt audio
doesn't need resampling on the server.

### [`MisoStreamingPlayer`](MisoSwift/Audio/MisoStreamingPlayer.swift)
`AVAudioEngine` + `AVAudioPlayerNode` consumer for the synthesis stream.
Decodes incoming int16 PCM chunks to float32 buffers and schedules each one
as it arrives. Tracks `firstFrameLatencyMs` so the demo can prove the
streaming pipeline (the playground UI shows this back as a yellow pill).

### SwiftUI demo
- **Synthesize tab** — text input, emotion sliders, voice picker, play.
  The "first frame in X ms" pill is the proof point.
- **Voices tab** — clone-new-voice sheet with live meter, 15s prompt,
  swipe-to-delete on the list.

## How to plug in the real API

Find the spot in `MisoSwiftApp.swift`:

```swift
@StateObject private var session = MisoSession(client: MockMisoClient())
```

Replace `MockMisoClient()` with `LiveMisoClient(baseURL: …, apiKey: …)`
once that class exists. Implement the five protocol methods against the
real HTTP endpoints — the comments in `MockMisoClient.swift` document
exactly which HTTP verb + path each one expects.

## Run locally

```sh
xcodegen generate
open MisoSwift.xcodeproj
# Cmd+R on any iPhone simulator
```

No backend required — everything runs against the mock.

## Stack

iOS 17 · Swift 5.9 · SwiftUI · AVFoundation · `AsyncThrowingStream` ·
no third-party deps

## Who built this

Sushanth Tiruvaipati. Solo iOS dev with ~15 App Store apps shipped. Most
relevant production work: cloned-voice infra on
[Audexa](https://apps.apple.com/us/app/audexa-ai-radio/id6748062697) and
ReadAloud AI (OpenVoice v2 + Chatterbox + Kokoro, Fly + Hetzner backend,
streaming audio over HTTP). The voice-cloning + streaming-playback shape
in this repo is the one I'd ship for real Miso integration if asked.
