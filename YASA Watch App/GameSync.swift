//
//  GameSync.swift
//
//  Keeps the phone and Watch on the same score. Each device counts the changes made on it,
//  and every update carries both counts, so either one can tell whose copy is newer without
//  comparing clocks. If both changed while apart, neither is newer and the person is asked.
//  This file exists in both app targets; keep the two identical.
//

import SwiftUI

/// Two copies of a game that were both changed while the devices were apart.
struct SyncConflict {
    /// The other device's update, applied if the person picks it.
    let update: [String: Any]
    let edits: [String: Int]
    let remoteScore: String
    let remoteChanged: Date
}

extension GameState {
    #if os(watchOS)
    static let thisDevice = "watch", thisDeviceName = "Watch", otherDeviceName = "iPhone"
    #else
    static let thisDevice = "phone", thisDeviceName = "iPhone", otherDeviceName = "Watch"
    #endif

    /// What to send back after receiving an update.
    enum SyncReply {
        case none
        /// The other device is behind, or doesn't know the scores differ.
        case state
        /// The other device missed that this game was reset.
        case reset(Date)
    }

    /// Call on every change made on this device, before saving and sending it.
    func recordEdit() {
        edits[device, default: 0] += 1
        lastChanged = Date()
    }

    // MARK: - Sending

    func syncPayload() -> [String: Any] {
        var payload: [String: Any] = [
            "teamAName": teamAName,
            "teamBName": teamBName,
            "scoreA": scoreA,
            "scoreB": scoreB,
            "breaksA": breaksA,
            "breaksB": breaksB,
            "pullingTeam": pullingTeam,
            "initialPuller": initialPuller,
            "rotationCycle": rotationCycle,
            "rotationIndex": rotationIndex,
            "rotationStart": rotationStart,
            "useLineRolling": useLineRolling,
            "openCount": openCount,
            "fmpCount": fmpCount,
            "openCursor": openCursor,
            "fmpCursor": fmpCursor,
            "targetPoints": targetPoints,
            "totalPoints": totalPoints,
            "halftimeReached": halftimeReached,
            "gameStarted": gameStarted,
            "gameStartDate": gameStartDate.timeIntervalSince1970,
            "winningTeam": winningTeam,
            "paletteIndex": paletteIndex,
            "edits": edits,
            "lastChanged": lastChanged.timeIntervalSince1970,
            "history": history.map(\.packed)
        ]
        if let finishedAt { payload["finishedAt"] = finishedAt.timeIntervalSince1970 }
        if let lastEndedGame { payload["lastEndedGame"] = lastEndedGame.timeIntervalSince1970 }
        return payload
    }

    // MARK: - Receiving

    func receive(_ payload: [String: Any]) -> SyncReply {
        guard payload["gameStarted"] as? Bool == true else {
            // A device on its setup screen must not wipe a game in progress here.
            // Ending a game is always sent as an explicit reset.
            guard !gameStarted else { return .state }
            applySetup(payload)
            return .none
        }

        let remoteStart = Self.date(payload["gameStartDate"])
        if let lastEndedGame, isSameMoment(remoteStart, lastEndedGame) { return .reset(lastEndedGame) }

        // After a relaunch, compare with the game waiting to be resumed instead of losing it.
        if !gameStarted, isSameMoment(remoteStart, Self.savedGame()?.gameStartDate) {
            _ = loadSavedState()
        }
        guard gameStarted else {
            apply(payload)
            return .none
        }

        let remoteEdits = payload["edits"] as? [String: Int] ?? [:]
        if isSameMoment(remoteStart, gameStartDate) {
            if Self.includes(edits, remoteEdits) {
                return edits == remoteEdits ? .none : .state
            }
            if Self.includes(remoteEdits, edits) {
                apply(payload)
                return .none
            }
            if hasSameResult(as: payload) {
                // Both people entered the same point.
                edits = Self.merged(edits, remoteEdits)
                syncConflict = nil
                saveUnlessFinished()
                return .none
            }
        } else if let remoteIsNewer = isReplacement(payload, startedAt: remoteStart) {
            guard remoteIsNewer else { return .state }
            apply(payload)
            return .none
        }

        if let known = syncConflict?.edits, Self.includes(known, remoteEdits) { return .none }
        syncConflict = SyncConflict(
            update: payload, edits: remoteEdits,
            remoteScore: "\(payload["scoreA"] as? Int ?? 0)–\(payload["scoreB"] as? Int ?? 0)",
            remoteChanged: Self.date(payload["lastChanged"]) ?? .distantPast
        )
        return .state
    }

    struct ConflictChoice: Identifiable {
        let isLocal: Bool
        let label: String
        var id: Bool { isLocal }
    }

    /// Both scores with the time each was entered. The newer one is first, as it is usually right.
    func conflictChoices(_ conflict: SyncConflict) -> [ConflictChoice] {
        let sameMinute = Calendar.current.isDate(lastChanged, equalTo: conflict.remoteChanged, toGranularity: .minute)
        func time(_ date: Date) -> String {
            date.formatted(date: .omitted, time: sameMinute ? .standard : .shortened)
        }
        let local = ConflictChoice(isLocal: true, label: "\(Self.thisDeviceName) \(scoreA)–\(scoreB), \(time(lastChanged))")
        let remote = ConflictChoice(isLocal: false, label: "\(Self.otherDeviceName) \(conflict.remoteScore), \(time(conflict.remoteChanged))")
        return lastChanged >= conflict.remoteChanged ? [local, remote] : [remote, local]
    }

    /// Settles a conflict on both devices.
    func resolveConflict(keepingLocal: Bool) {
        guard let conflict = syncConflict else { return }
        let settled = Self.merged(edits, conflict.edits)
        if !keepingLocal { apply(conflict.update) }
        syncConflict = nil
        edits = settled
        recordEdit()
        saveUnlessFinished()
        sendToOtherDevice()
    }

    /// For two different games: whether the other device's game replaces this one,
    /// or nil if both have points that would be lost.
    private func isReplacement(_ payload: [String: Any], startedAt remoteStart: Date?) -> Bool? {
        // The other device already reset the game that is still open here.
        if isSameMoment(Self.date(payload["lastEndedGame"]), gameStartDate) { return true }

        let remoteIsLater = (remoteStart ?? .distantPast) > gameStartDate
        let earlierIsFinished = remoteIsLater ? finishedAt != nil : payload["finishedAt"] != nil
        if earlierIsFinished { return remoteIsLater }

        let localHasPoints = scoreA + scoreB > 0
        let remoteHasPoints = (payload["scoreA"] as? Int ?? 0) + (payload["scoreB"] as? Int ?? 0) > 0
        if localHasPoints && remoteHasPoints { return nil }
        return localHasPoints == remoteHasPoints ? remoteIsLater : remoteHasPoints
    }

    private func hasSameResult(as payload: [String: Any]) -> Bool {
        payload["scoreA"] as? Int == scoreA
            && payload["scoreB"] as? Int == scoreB
            && payload["breaksA"] as? Int == breaksA
            && payload["breaksB"] as? Int == breaksB
            && payload["pullingTeam"] as? String == pullingTeam
            && payload["rotationIndex"] as? Int == rotationIndex
            && (payload["finishedAt"] != nil) == (finishedAt != nil)
    }

    /// Whether the first copy contains every change in the second.
    private static func includes(_ first: [String: Int], _ second: [String: Int]) -> Bool {
        second.allSatisfy { first[$0.key, default: 0] >= $0.value }
    }

    private static func merged(_ first: [String: Int], _ second: [String: Int]) -> [String: Int] {
        first.merging(second, uniquingKeysWith: max)
    }

    // MARK: - Applying

    private func applySetup(_ payload: [String: Any]) {
        teamAName = payload["teamAName"] as? String ?? teamAName
        teamBName = payload["teamBName"] as? String ?? teamBName
        pullingTeam = payload["pullingTeam"] as? String ?? pullingTeam
        initialPuller = payload["initialPuller"] as? String ?? initialPuller
        rotationStart = payload["rotationStart"] as? String ?? rotationStart
        useLineRolling = payload["useLineRolling"] as? Bool ?? useLineRolling
        openCount = payload["openCount"] as? Int ?? openCount
        fmpCount = payload["fmpCount"] as? Int ?? fmpCount
        targetPoints = payload["targetPoints"] as? Int ?? targetPoints
    }

    private func apply(_ payload: [String: Any]) {
        let startDate = Self.date(payload["gameStartDate"]) ?? gameStartDate
        let isSameGame = gameStarted && isSameMoment(startDate, gameStartDate)

        applySetup(payload)
        scoreA = payload["scoreA"] as? Int ?? scoreA
        scoreB = payload["scoreB"] as? Int ?? scoreB
        breaksA = payload["breaksA"] as? Int ?? breaksA
        breaksB = payload["breaksB"] as? Int ?? breaksB
        rotationCycle = payload["rotationCycle"] as? [String] ?? rotationCycle
        rotationIndex = payload["rotationIndex"] as? Int ?? rotationIndex
        openCursor = payload["openCursor"] as? Int ?? openCursor
        fmpCursor = payload["fmpCursor"] as? Int ?? fmpCursor
        totalPoints = payload["totalPoints"] as? Int ?? totalPoints
        halftimeReached = payload["halftimeReached"] as? Bool ?? halftimeReached
        edits = payload["edits"] as? [String: Int] ?? [:]
        lastChanged = Self.date(payload["lastChanged"]) ?? Date()
        history = (payload["history"] as? [[Int]] ?? []).compactMap { GameStateSnapshot(packed: $0) }
        gameStartDate = startDate
        gameStarted = true
        syncConflict = nil

        if let remotePalette = payload["paletteIndex"] as? Int { usePalette(remotePalette) }

        finishedAt = Self.date(payload["finishedAt"])
        if finishedAt != nil {
            winningTeam = payload["winningTeam"] as? String ?? (scoreA >= scoreB ? "a" : "b")
        } else {
            winningTeam = ""
        }
        if !isSameGame || !halftimeReached || finishedAt != nil { showHalftimeModal = false }
        showWinnerModal = finishedAt != nil
        saveUnlessFinished()
    }

    private func saveUnlessFinished() {
        if finishedAt == nil { saveState() } else { clearSavedState() }
    }
}

// MARK: - Asking which score is right

extension View {
    /// Only the alert on the visible screen can appear, so the finish sheet has its own.
    func syncConflictAlert(_ gameState: GameState, onFinishScreen: Bool = false) -> some View {
        modifier(SyncConflictAlert(gameState: gameState, onFinishScreen: onFinishScreen))
    }
}

private struct SyncConflictAlert: ViewModifier {
    @ObservedObject var gameState: GameState
    let onFinishScreen: Bool

    @State private var isShowing = false

    private var isNeeded: Bool {
        gameState.syncConflict != nil && gameState.showWinnerModal == onFinishScreen
    }

    func body(content: Content) -> some View {
        content
            .task(id: [isNeeded, isShowing]) {
                if isNeeded && !isShowing {
                    // The system drops an alert that arrives while another alert or sheet is
                    // still closing, such as "Resume Game?" when the other device's game arrives.
                    try? await Task.sleep(for: .seconds(1))
                    if !Task.isCancelled { isShowing = true }
                } else if !isNeeded && isShowing {
                    isShowing = false
                }
            }
            .alert("Which score is right?", isPresented: $isShowing, presenting: gameState.syncConflict) { conflict in
                ForEach(gameState.conflictChoices(conflict)) { choice in
                    Button(choice.label) { gameState.resolveConflict(keepingLocal: choice.isLocal) }
                }
            } message: { _ in
                Text("You scored on both while apart. Newest first.")
            }
    }
}
