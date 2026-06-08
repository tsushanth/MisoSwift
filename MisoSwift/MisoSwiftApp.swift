//
//  MisoSwiftApp.swift
//  MisoSwift
//

import SwiftUI

@MainActor
final class MisoSession: ObservableObject {
    let client: MisoClient
    @Published var voices: [MisoVoice] = []
    init(client: MisoClient) { self.client = client }

    func refresh() async {
        voices = (try? await client.listVoices()) ?? []
    }
}

@main
struct MisoSwiftApp: App {
    @StateObject private var session = MisoSession(client: MockMisoClient())

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environmentObject(session)
                .task { await session.refresh() }
        }
    }
}
