//
//  VoicesView.swift
//  MisoSwift
//
//  Voice library + clone-new-voice flow. List shows cloned voices with
//  duration + created date; tap "+" opens the prompt sheet that walks the
//  user through a 15-second recording.
//

import SwiftUI

struct VoicesView: View {
    @EnvironmentObject private var session: MisoSession
    @State private var showCloneSheet = false

    var body: some View {
        NavigationStack {
            Group {
                if session.voices.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("Voices")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCloneSheet = true } label: {
                        Image(systemName: "mic.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showCloneSheet) {
                CloneVoiceSheet()
                    .environmentObject(session)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.wave.2")
                .font(.system(size: 56))
                .foregroundStyle(.pink.opacity(0.7))
            Text("No voices yet")
                .font(.title3.weight(.semibold))
            Text("Record a 15-second prompt and Miso will clone the voice in a single shot.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Clone a voice") { showCloneSheet = true }
                .buttonStyle(.borderedProminent)
                .tint(.pink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        List {
            ForEach(session.voices) { v in
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color.pink.opacity(0.15)).frame(width: 44, height: 44)
                        Image(systemName: "waveform").foregroundStyle(.pink)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.name).font(.headline)
                        Text("\(Int(v.durationSec))s · cloned \(v.createdAt.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .swipeActions {
                    Button(role: .destructive) {
                        Task {
                            try? await session.client.deleteVoice(id: v.id)
                            await session.refresh()
                        }
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }
}

private struct CloneVoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: MisoSession
    @State private var recorder = MisoRecorder()
    @State private var name = ""
    @State private var error: String?
    @State private var isUploading = false

    private static let prompt = "The first time I heard the ocean, I thought I'd remember it forever. I was wrong, but it didn't matter, because the second time felt like the first time too."

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Read this aloud for about 15 seconds:")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(Self.prompt)
                    .font(.body.italic())
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))

                TextField("Voice name (e.g., \"Aoden\")", text: $name)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))

                meter
                Spacer()
                recordButton

                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
            .padding(16)
            .navigationTitle("Clone a voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        recorder.cancel()
                        dismiss()
                    }
                    .disabled(isUploading)
                }
            }
        }
    }

    private var meter: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(.tertiarySystemFill))
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [.pink, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(recorder.meterLevel))
                        .animation(.linear(duration: 0.1), value: recorder.meterLevel)
                }
            }
            .frame(height: 12)
            Text("\(Int(recorder.elapsed))s recorded")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var recordButton: some View {
        Button {
            handleTap()
        } label: {
            HStack(spacing: 8) {
                if isUploading {
                    ProgressView().tint(.white)
                    Text("Cloning…")
                } else if recorder.state == .recording {
                    Image(systemName: "stop.fill")
                    Text("Stop")
                } else {
                    Image(systemName: "record.circle.fill")
                    Text("Record")
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(recorder.state == .recording ? Color.red : Color.pink,
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(isUploading || (recorder.state == .idle && name.trimmingCharacters(in: .whitespaces).isEmpty))
    }

    private func handleTap() {
        switch recorder.state {
        case .idle:
            Task {
                guard await recorder.requestPermission() else {
                    error = "Microphone permission denied."
                    return
                }
                do {
                    try recorder.start()
                } catch {
                    self.error = error.localizedDescription
                }
            }
        case .recording:
            guard let data = recorder.stop() else { return }
            uploadClone(data: data)
        case .processing:
            return
        }
    }

    private func uploadClone(data: Data) {
        isUploading = true
        error = nil
        Task {
            defer { isUploading = false }
            do {
                _ = try await session.client.cloneVoice(name: name, audioData: data, contentType: "audio/wav")
                await session.refresh()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
