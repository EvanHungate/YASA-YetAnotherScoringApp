//
//  ContentView.swift
//  YASA Watch App
//
//  Created by Evan Hungate on 2026-01-07.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var gameState: GameState
    @State private var showResumeAlert = false

    var body: some View {
        Group {
            if gameState.gameStarted {
                TabView {
                    GameView(gameState: gameState)
                        .tabItem {
                            Label("Game", systemImage: "sportscourt")
                        }

                    ControlsView(gameState: gameState)
                        .tabItem {
                            Label("Controls", systemImage: "gearshape")
                        }
                }
                .preferredColorScheme(.dark)
                // Attached here so finishing from the Controls page shows the result too.
                .sheet(isPresented: $gameState.showWinnerModal) {
                    FinishView(gameState: gameState)
                        .interactiveDismissDisabled(true)
                        .syncConflictAlert(gameState, onFinishScreen: true)
                }
            } else {
                SetupView(gameState: gameState)
                    .preferredColorScheme(.dark)
            }
        }
        .syncConflictAlert(gameState)
        .onAppear {
            // Check for saved game on app launch
            if GameState.hasSavedGame() && !gameState.gameStarted {
                showResumeAlert = true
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
}

#Preview {
    ContentView()
}
