//
//  PlaygroundView.swift
//  MisoSwift
//
//  TTS playground — text + emotion sliders + voice picker + play. This is the
//  surface that sells Miso's emotive control: changing the sliders should
//  audibly change the output, even via the mock (the sine sweep is modulated
//  by the same parameters Miso One uses on the real model).
//

import SwiftUI

struct PlaygroundView: View {
    @EnvironmentObject private var session: MisoSession

    @State private var text: String = "Hi there. I really do love how this sounds when I read it slowly. What do you think?"
    @State private var selectedVoiceId: String?
    @State private var emotion: MisoEmotion = .neutral
    @State private var player = MisoStreamingPlayer()
    @State private var lastLatencyMs: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    voicePicker
                    textInput
                    emotionSliders
                    playButton
                    if let lastLatencyMs {
                        latencyPill(lastLatencyMs)
                    }
                    statusRow
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .navigationTitle("Synthesize")
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
        }
    }

    private var voicePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Voice").font(.caption).foregroundStyle(.secondary)
            if session.voices.isEmpty {
                Text("Clone a voice on the Voices tab to start.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(session.voices) { voice in
                            voiceChip(voice)
                        }
                    }
                }
            }
        }
    }

    private func voiceChip(_ voice: MisoVoice) -> some View {
        let isSelected = selectedVoiceId == voice.id
        return Button {
            selectedVoiceId = voice.id
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "person.wave.2.fill")
                Text(voice.name).font(.caption).lineLimit(1)
            }
            .frame(width: 90, height: 64)
            .padding(.horizontal, 8)
            .background(isSelected ? Color.pink : Color(.secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 12))
            .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var textInput: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Text").font(.caption).foregroundStyle(.secondary)
            TextField("Type something for Miso to read…", text: $text, axis: .vertical)
                .lineLimit(3...6)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var emotionSliders: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Emotion").font(.caption).foregroundStyle(.secondary)
            VStack(spacing: 12) {
                slider("Arousal", value: $emotion.arousal, range: 0...1, leftLabel: "calm", rightLabel: "energetic")
                slider("Valence", value: $emotion.valence, range: 0...1, leftLabel: "sad", rightLabel: "happy")
                slider("Pace",    value: $emotion.pace,    range: 0.7...1.3, leftLabel: "slower", rightLabel: "faster")
                slider("Emphasis",value: $emotion.emphasis,range: 0...1, leftLabel: "monotone", rightLabel: "dramatic")
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                        leftLabel: String, rightLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range).tint(.pink)
            HStack {
                Text(leftLabel).font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Text(rightLabel).font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }

    private var playButton: some View {
        Button {
            handleSynthesize()
        } label: {
            HStack(spacing: 8) {
                if player.state == .playing || player.state == .buffering {
                    ProgressView().tint(.white)
                    Text(player.state == .buffering ? "Buffering…" : "Playing…")
                } else {
                    Image(systemName: "play.fill")
                    Text("Synthesize & play")
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(canSynthesize ? Color.pink : Color.pink.opacity(0.4),
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .disabled(!canSynthesize)
        .buttonStyle(.plain)
    }

    private func latencyPill(_ ms: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.fill").foregroundStyle(.yellow)
            Text("First frame in \(ms) ms")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }

    @ViewBuilder
    private var statusRow: some View {
        if case .failed(let msg) = player.state {
            Text("Error: \(msg)")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private var canSynthesize: Bool {
        !text.trimmingCharacters(in: .whitespaces).isEmpty
            && selectedVoiceId != nil
            && player.state != .playing && player.state != .buffering
    }

    private func handleSynthesize() {
        guard let voiceId = selectedVoiceId else { return }
        let request = MisoSynthesisRequest(
            text: text, voiceId: voiceId, emotion: emotion, sampleRate: 24000
        )
        let stream = session.client.synthesize(request)
        player.play(stream: stream, sampleRate: 24000)
        // Latency is observed by the player itself; copy out when first frame arrives.
        Task {
            for _ in 0..<60 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if let ms = player.firstFrameLatencyMs {
                    lastLatencyMs = ms
                    return
                }
            }
        }
    }
}
