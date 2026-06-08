//
//  RootTabs.swift
//  MisoSwift
//

import SwiftUI

struct RootTabs: View {
    var body: some View {
        TabView {
            PlaygroundView()
                .tabItem { Label("Synthesize", systemImage: "waveform") }
            VoicesView()
                .tabItem { Label("Voices", systemImage: "person.wave.2.fill") }
        }
        .tint(.pink)
    }
}
