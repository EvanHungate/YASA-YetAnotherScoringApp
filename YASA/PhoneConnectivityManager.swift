//
//  PhoneConnectivityManager.swift
//  YASA
//
//  Manages WatchConnectivity session for syncing with Apple Watch (iOS side)
//

import Foundation
import WatchConnectivity
import Combine
import Photos

class PhoneConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneConnectivityManager()

    @Published var isReachable = false
    @Published var isActivated = false
    @Published var isPaired = false
    @Published var isWatchAppInstalled = false

    /// Most recent time a scorecard was saved to Photos (drives status UI).
    @Published var lastSavedDate: Date?
    /// Most recent receive/save error (drives status UI).
    @Published var lastError: String?

    weak var gameState: GameState?

    private override init() {
        super.init()
    }

    /// Activate connectivity session with reference to game state
    func activate(with gameState: GameState) {
        self.gameState = gameState

        guard WCSession.isSupported() else {
            print("[PhoneConnectivity] WatchConnectivity not supported")
            return
        }

        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Send current game state to Watch
    func sendGameState() {
        guard let gameState else {
            print("[PhoneConnectivity] No game state to send")
            return
        }

        guard WCSession.default.activationState == .activated else {
            print("[PhoneConnectivity] Session not activated")
            return
        }

        guard WCSession.default.isPaired && WCSession.default.isWatchAppInstalled else {
            print("[PhoneConnectivity] Watch not paired or app not installed")
            return
        }

        let message: [String: Any] = [
            "type": "GAME_STATE_UPDATE",
            "payload": gameState.syncPayload()
        ]

        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { error in
                print("[PhoneConnectivity] Failed to send message: \(error.localizedDescription)")
                Self.leaveForLater(message)
            }
        } else {
            Self.leaveForLater(message)
        }
    }

    /// The Watch gets this when it next wakes. Only the latest is kept, which is all it needs.
    nonisolated private static func leaveForLater(_ message: [String: Any]) {
        do {
            try WCSession.default.updateApplicationContext(message)
        } catch {
            print("[PhoneConnectivity] Failed to leave an update: \(error.localizedDescription)")
        }
    }

    /// Tell the Watch that a game was reset, so it returns to setup too.
    func sendGameReset(gameStartDate: Date) {
        guard WCSession.default.activationState == .activated else {
            print("[PhoneConnectivity] Session not activated")
            return
        }

        guard WCSession.default.isPaired && WCSession.default.isWatchAppInstalled else {
            print("[PhoneConnectivity] Watch not paired or app not installed")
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

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            if let error = error {
                print("[PhoneConnectivity] Activation failed: \(error.localizedDescription)")
                return
            }

            self.isActivated = activationState == .activated
            self.isReachable = session.isReachable
            self.isPaired = session.isPaired
            self.isWatchAppInstalled = session.isWatchAppInstalled

            print("[PhoneConnectivity] Session activated - paired: \(session.isPaired), watch app installed: \(session.isWatchAppInstalled), reachable: \(session.isReachable)")

            // Send current state when session activates
            if activationState == .activated && session.isReachable {
                self.sendGameState()
            }
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {
        print("[PhoneConnectivity] Session became inactive")
    }

    func sessionDidDeactivate(_ session: WCSession) {
        print("[PhoneConnectivity] Session deactivated - reactivating")
        session.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isReachable = session.isReachable
            print("[PhoneConnectivity] Reachability changed: \(session.isReachable)")

            // Send current state when Watch becomes reachable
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

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The system deletes file.fileURL once this method returns, so copy it out synchronously.
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("incoming-\(UUID().uuidString).png")
        do {
            try FileManager.default.copyItem(at: file.fileURL, to: dest)
        } catch {
            DispatchQueue.main.async { self.lastError = "Receive failed: \(error.localizedDescription)" }
            return
        }
        saveScorecardToPhotos(dest)
    }

    /// Saves a locally-rendered scorecard image to Photos (used by the in-app finish screen).
    func saveScorecard(imageFileURL url: URL) {
        saveScorecardToPhotos(url)
    }

    // Requires INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription on the iOS "YASA" target
    // (Debug + Release, set in project.pbxproj); otherwise requestAuthorization returns
    // .denied and the system permission prompt never appears.
    private func saveScorecardToPhotos(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] authStatus in
            guard authStatus == .authorized || authStatus == .limited else {
                DispatchQueue.main.async { self?.lastError = "Photos permission denied" }
                try? FileManager.default.removeItem(at: url)
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    if success {
                        self?.lastSavedDate = Date()
                        self?.lastError = nil
                    } else {
                        self?.lastError = error?.localizedDescription ?? "Save failed"
                    }
                }
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    // MARK: - Private Methods

    private func handleIncomingMessage(_ message: [String: Any], isLive: Bool) {
        guard let type = message["type"] as? String else {
            print("[PhoneConnectivity] Invalid message format")
            return
        }

        print("[PhoneConnectivity] Received message type: \(type)")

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
            sendGameState()

        default:
            print("[PhoneConnectivity] Unknown message type: \(type)")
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
}
