//
//  YASAApp.swift
//  YASA Watch App
//
//  Created by Evan Hungate on 2026-01-07.
//

import SwiftUI

@main
struct YASA_Watch_AppApp: App {
    @StateObject private var gameState: GameState

    init() {
        let gameState = GameState()
        _gameState = StateObject(wrappedValue: gameState)
        // Not in onAppear: the system can launch the app in the background to deliver an
        // update, without showing any views.
        WatchConnectivityManager.shared.activate(with: gameState)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(gameState)
        }
    }
}
