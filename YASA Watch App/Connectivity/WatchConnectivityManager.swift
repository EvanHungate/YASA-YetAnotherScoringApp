//
//  WatchConnectivityManager.swift
//  YASA Watch App
//
//  Manages WatchConnectivity session for syncing with iPhone
//

import Foundation
import WatchConnectivity
import Combine

class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()

    @Published var isReachable = false
    @Published var isActivated = false

    weak var gameState: GameState?

    private override init() {
        super.init()
    }

    /// Activate connectivity session with reference to game state
    func activate(with gameState: GameState) {
        self.gameState = gameState

        guard WCSession.isSupported() else {
            print("[WatchConnectivity] Not supported on this device")
            return
        }

        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Send current game state to iPhone
    func sendGameState() {
        guard let gameState = gameState else {
            print("[WatchConnectivity] No game state to send")
            return
        }

        guard WCSession.default.activationState == .activated else {
            print("[WatchConnectivity] Session not activated")
            return
        }

        // Don't send if game hasn't started
        guard gameState.gameStarted else {
            return
        }

        // Convert game state to dictionary
        let message: [String: Any] = [
            "type": "GAME_STATE_UPDATE",
            "payload": gameState.syncPayload()
        ]

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("[WatchConnectivity] Failed to send message: \(error.localizedDescription)")
                Self.leaveForLater(message)
            }
        } else {
            Self.leaveForLater(message)
        }
    }

    /// The iPhone gets this when it next wakes. Only the latest is kept, which is all it needs.
    nonisolated private static func leaveForLater(_ message: [String: Any]) {
        do {
            try WCSession.default.updateApplicationContext(message)
        } catch {
            print("[WatchConnectivity] Failed to leave an update: \(error.localizedDescription)")
        }
    }

    /// Tell the iPhone that a game was reset, so it returns to setup too.
    func sendGameReset(gameStartDate: Date) {
        guard WCSession.default.activationState == .activated else {
            print("[WatchConnectivity] Session not activated")
            return
        }

        let message: [String: Any] = [
            "type": "GAME_RESET",
            "gameStartDate": gameStartDate.timeIntervalSince1970
        ]

        if WCSession.default.isReachable {
            // Queue it if immediate delivery fails; nothing later would repeat a lost reset.
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(message)
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    /// Queues the rendered scorecard PNG for background transfer to the iPhone,
    /// which saves it to Photos. Works whether or not the iPhone is currently reachable.
    func sendScorecard(fileURL: URL) {
        guard WCSession.isSupported() else { return }
        guard WCSession.default.activationState == .activated else {
            print("[WatchConnectivity] Session not activated; cannot send scorecard")
            return
        }
        WCSession.default.transferFile(fileURL, metadata: ["type": "scorecard"])
        print("[WatchConnectivity] Queued scorecard file for iPhone")
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            if let error = error {
                print("[WatchConnectivity] Activation failed: \(error.localizedDescription)")
                return
            }

            self.isActivated = activationState == .activated
            self.isReachable = session.isReachable

            print("[WatchConnectivity] Session activated, reachable: \(session.isReachable)")

            // Request state from iPhone after activation
            if activationState == .activated {
                self.requestState()
            }
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
            print("[WatchConnectivity] Reachability changed: \(session.isReachable)")

            // Send current state when iPhone becomes reachable
            if session.isReachable {
                self.sendGameState()
            }
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        DispatchQueue.main.async {
            self.handleIncomingMessage(message, isLive: true)
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any] = [:]) {
        DispatchQueue.main.async {
            self.handleIncomingMessage(userInfo, isLive: false)
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        DispatchQueue.main.async {
            self.handleIncomingMessage(applicationContext, isLive: false)
        }
    }

    // MARK: - Private Methods

    private func handleIncomingMessage(_ message: [String: Any], isLive: Bool) {
        guard let type = message["type"] as? String else {
            print("[WatchConnectivity] Invalid message format")
            return
        }

        print("[WatchConnectivity] Received message type: \(type)")

        switch type {
        case "GAME_STATE_UPDATE":
            if let payload = message["payload"] as? [String: Any] {
                updateGameState(from: payload, isLive: isLive)
            }

        case "GAME_RESET":
            if let startDate = message["gameStartDate"] as? Double {
                gameState?.applyRemoteReset(gameStartDate: Date(timeIntervalSince1970: startDate))
            }

        case "STATE_REQUEST":
            // iPhone is requesting our current state
            sendGameState()

        default:
            print("[WatchConnectivity] Unknown message type: \(type)")
        }
    }

    private func updateGameState(from payload: [String: Any], isLive: Bool) {
        guard let gameState else { return }

        switch gameState.receive(payload) {
        case .none:
            break
        case .state:
            // An update that waited to be delivered may be out of date by now, so only
            // a live one shows what the other device has.
            if isLive || gameState.syncConflict != nil { sendGameState() }
        case .reset(let endedGame):
            sendGameReset(gameStartDate: endedGame)
        }
    }

    private func requestState() {
        guard WCSession.default.activationState == .activated else { return }

        let request: [String: Any] = [
            "type": "STATE_REQUEST"
        ]

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(request, replyHandler: nil)
            print("[WatchConnectivity] Requested state from iPhone")
        }
    }
}
