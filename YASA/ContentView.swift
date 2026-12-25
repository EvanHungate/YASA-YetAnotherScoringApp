//
//  ContentView.swift
//  YASA
//
//  Created by Evan Hungate on 2026-01-07.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var gameState: GameState
    @ObservedObject private var connectivity = PhoneConnectivityManager.shared
    @State private var showResumeAlert = false
    @State private var showControls = false
    @State private var showSavedBanner = false

    var body: some View {
        Group {
            if !gameState.gameStarted {
                SetupView(gameState: gameState)
            } else if showControls {
                ControlsView(gameState: gameState, showControls: $showControls)
            } else {
                GameView(gameState: gameState, showControls: $showControls)
            }
        }
        .preferredColorScheme(.dark)
        .syncConflictAlert(gameState)
        .overlay(alignment: .top) { saveStatusBanner }
        .onAppear {
            if GameState.hasSavedGame() && !gameState.gameStarted {
                showResumeAlert = true
            }
        }
        // The finish screen is shown by GameView, and the game can end on the Watch
        // while Controls is open here.
        .onChange(of: gameState.showWinnerModal) { _, isShowing in
            if isShowing { showControls = false }
        }
        .onChange(of: gameState.gameStarted) { _, isStarted in
            if !isStarted { showControls = false }
        }
        .onChange(of: connectivity.lastSavedDate) { _, newValue in
            guard newValue != nil else { return }
            withAnimation { showSavedBanner = true }
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { showSavedBanner = false }
            }
        }
        .onChange(of: gameState.gameStarted) { _, isStarted in
            // A game that arrives from the other device replaces the one we offered to resume.
            if isStarted { showResumeAlert = false }
        }
        .alert("Resume Game?", isPresented: $showResumeAlert) {
            Button("Resume") {
                // The other device may have scored since this was saved.
                if gameState.loadSavedState() { gameState.sendToOtherDevice() }
            }
            Button("New Game", role: .cancel) {
                gameState.discardSavedGame()
            }
        } message: {
            Text("You have a game in progress. Would you like to resume it?")
        }
    }

    @ViewBuilder
    private var saveStatusBanner: some View {
        if let error = connectivity.lastError {
            bannerLabel(error, systemImage: "exclamationmark.triangle.fill", tint: .red)
        } else if showSavedBanner {
            bannerLabel("Scorecard saved to Photos", systemImage: "checkmark.circle.fill", tint: .green)
        }
    }

    private func bannerLabel(_ text: String, systemImage: String, tint: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .foregroundStyle(tint)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

#Preview {
    ContentView()
        .environmentObject(GameState())
}
