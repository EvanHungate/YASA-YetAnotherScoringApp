//
//  GameState.swift
//  YASA Watch App
//
//  Game state management for Ultimate Frisbee scorekeeper
//

import SwiftUI
import Combine

// Represents a snapshot of the game state for undo functionality
struct GameStateSnapshot {
    let scoreA: Int
    let scoreB: Int
    let breaksA: Int
    let breaksB: Int
    let pullingTeam: String
    let halftimeReached: Bool
    let rotationIndex: Int
    let totalPoints: Int
    let openCursor: Int
    let fmpCursor: Int
}

// Represents the needs for Open and FMP players for a given ratio
struct RatioNeeds {
    let o: Int  // Open players needed
    let f: Int  // FMP players needed
}

// Codable struct for saving/loading game state
struct SavedGameState: Codable {
    let teamAName: String
    let teamBName: String
    let scoreA: Int
    let scoreB: Int
    let breaksA: Int
    let breaksB: Int
    let pullingTeam: String
    let initialPuller: String
    let rotationCycle: [String]
    let rotationIndex: Int
    let rotationStart: String
    let useLineRolling: Bool
    let openCount: Int
    let fmpCount: Int
    let openCursor: Int
    let fmpCursor: Int
    let targetPoints: Int
    let totalPoints: Int
    let halftimeReached: Bool
    // Optional so games saved by earlier versions still load.
    let halftimePending: Bool?
    let gameStartDate: Date?
    let paletteIndex: Int?
    let timestamp: Date
}

class GameState: ObservableObject {
    // Team configuration
    @Published var teamAName: String = "Team"
    @Published var teamBName: String = "Opposition"

    /// Position in `TeamPalette.all` of this game's colors. Setup already shows the next game's.
    @Published private(set) var paletteIndex: Int = GameState.nextPaletteIndex()
    var palette: TeamPalette { TeamPalette.at(paletteIndex) }

    // Scores and breaks
    @Published var scoreA: Int = 0
    @Published var scoreB: Int = 0
    @Published var breaksA: Int = 0
    @Published var breaksB: Int = 0

    // Pulling
    @Published var pullingTeam: String = "a"  // "a" or "b"
    @Published var initialPuller: String = "a"

    // Rotation
    @Published var rotationCycle: [String] = []
    @Published var rotationIndex: Int = 0
    @Published var rotationStart: String = "O"  // "O" or "F"

    // Line rolling
    @Published var useLineRolling: Bool = false
    @Published var openCount: Int = 7
    @Published var fmpCount: Int = 7
    @Published var openCursor: Int = 0
    @Published var fmpCursor: Int = 0

    // Game state
    @Published var targetPoints: Int = 15
    @Published var totalPoints: Int = 0
    @Published var halftimeReached: Bool = false
    @Published var gameStarted: Bool = false
    @Published var showHalftimeModal: Bool = false
    @Published var showWinnerModal: Bool = false
    @Published var winningTeam: String = ""

    // Timing (for Finish screen duration)
    @Published var gameStartDate: Date = Date()
    @Published var finishedAt: Date?

    /// The finish that was undone here, so the other device knows to reopen the game too.
    private var undoneFinish: Date?

    // Transient break-celebration triggers (incremented to retrigger the animation view)
    @Published var breakTriggerA: Int = 0
    @Published var breakTriggerB: Int = 0

    // History for undo
    private var history: [GameStateSnapshot] = []

    // The implicit main-actor deinit crashes when a test releases a GameState on the
    // iOS and watchOS 26.2 simulators. There is nothing to clean up here.
    nonisolated deinit {}

    // MARK: - Setup Functions

    /// Builds the rotation cycle based on starting ratio
    func buildRotation(startRatio: String) -> [String] {
        let A = startRatio
        let B = startRatio == "O" ? "F" : "O"
        return ["\(A)2", "\(B)1", "\(B)2", "\(A)1"]
    }

    /// Returns the player needs for a given ratio label
    func ratioNeeds(label: String) -> RatioNeeds {
        let isO = label.starts(with: "O")
        return RatioNeeds(o: isO ? 4 : 3, f: isO ? 3 : 4)
    }

    /// Starts a new game with the configured settings
    func startGame() {
        // Build rotation cycle
        rotationCycle = buildRotation(startRatio: rotationStart)

        // Reset all state
        scoreA = 0
        scoreB = 0
        breaksA = 0
        breaksB = 0
        pullingTeam = initialPuller
        halftimeReached = false
        rotationIndex = 0
        totalPoints = 0
        openCursor = 0
        fmpCursor = 0
        history = []
        showHalftimeModal = false
        showWinnerModal = false
        winningTeam = ""
        gameStartDate = Date()
        finishedAt = nil

        gameStarted = true
        rememberPalette()

        // Save initial game state
        saveState()

        // Sync to iPhone
        WatchConnectivityManager.shared.sendGameState()
    }

    // MARK: - Game Logic Functions

    /// Handles scoring for a team
    func score(team: String) {
        // 1. Save history for undo
        saveHistory()

        // 2. Update score
        if team == "a" {
            scoreA += 1
        } else {
            scoreB += 1
        }
        totalPoints += 1

        // 3. Check for break
        if team == pullingTeam {
            if team == "a" {
                breaksA += 1
                breakTriggerA += 1
            } else {
                breaksB += 1
                breakTriggerB += 1
            }
        }

        // 4. Advance rotation and lines
        advanceLines()
        rotationIndex = (rotationIndex + 1) % 4

        // 5. Update pulling team (scoring team pulls next)
        pullingTeam = team

        // 6. Check halftime (first time either team reaches half of target)
        let halftimeThreshold = Int(ceil(Double(targetPoints) / 2.0))
        if !halftimeReached && (scoreA >= halftimeThreshold || scoreB >= halftimeThreshold) {
            halftimeReached = true
            showHalftimeModal = true
            saveState()
            // Sync to iPhone
            WatchConnectivityManager.shared.sendGameState()
            return  // Don't check for win yet, let user acknowledge halftime first
        }

        // 7. Check for win
        let currentScore = team == "a" ? scoreA : scoreB
        if currentScore >= targetPoints {
            winningTeam = team
            finishedAt = Date()
            showWinnerModal = true
            // Clear saved state when game ends
            clearSavedState()
            // Sync to iPhone
            WatchConnectivityManager.shared.sendGameState()
        } else {
            // Save state after each score (if game isn't over)
            saveState()
            // Sync to iPhone
            WatchConnectivityManager.shared.sendGameState()
        }
    }

    /// Manually finishes the game (e.g. "Finish Game" in Controls), regardless of score.
    func finishGame() {
        winningTeam = scoreA >= scoreB ? "a" : "b"
        finishedAt = Date()
        showWinnerModal = true
        clearSavedState()
        WatchConnectivityManager.shared.sendGameState()
    }

    /// Game duration so far (live while playing, frozen once finished).
    var elapsedSeconds: Int {
        let end = finishedAt ?? Date()
        return max(0, Int(end.timeIntervalSince(gameStartDate)))
    }

    func formattedDuration() -> String {
        let total = elapsedSeconds
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Controls overrides

    func adjustScore(team: String, delta: Int) {
        if team == "a" {
            scoreA = max(0, scoreA + delta)
        } else {
            scoreB = max(0, scoreB + delta)
        }
        saveState()
        WatchConnectivityManager.shared.sendGameState()
    }

    func adjustBreaks(team: String, delta: Int) {
        if team == "a" {
            breaksA = max(0, breaksA + delta)
        } else {
            breaksB = max(0, breaksB + delta)
        }
        saveState()
        WatchConnectivityManager.shared.sendGameState()
    }

    func setPullingOverride(team: String) {
        pullingTeam = team
        saveState()
        WatchConnectivityManager.shared.sendGameState()
    }

    func setRatioIndex(_ index: Int) {
        guard index >= 0 && index < rotationCycle.count else { return }
        rotationIndex = index
        saveState()
        WatchConnectivityManager.shared.sendGameState()
    }

    /// Continues from halftime
    func continueFromHalftime() {
        showHalftimeModal = false
        // Switch pulling team to opposite of initial puller
        pullingTeam = initialPuller == "a" ? "b" : "a"

        // Check for win after halftime
        if scoreA >= targetPoints {
            winningTeam = "a"
            finishedAt = Date()
            showWinnerModal = true
            clearSavedState()
            WatchConnectivityManager.shared.sendGameState()
        } else if scoreB >= targetPoints {
            winningTeam = "b"
            finishedAt = Date()
            showWinnerModal = true
            clearSavedState()
            WatchConnectivityManager.shared.sendGameState()
        } else {
            // Save state after halftime
            saveState()
            WatchConnectivityManager.shared.sendGameState()
        }
    }

    /// Advances the line cursors based on players used
    func advanceLines() {
        guard useLineRolling && rotationIndex < rotationCycle.count else { return }
        let label = rotationCycle[rotationIndex]
        let needs = ratioNeeds(label: label)

        openCursor = (openCursor + needs.o) % openCount
        fmpCursor = (fmpCursor + needs.f) % fmpCount
    }

    /// Returns the current line display string
    func currentLineDisplay() -> String {
        guard useLineRolling && gameStarted && rotationIndex < rotationCycle.count else { return "" }

        let label = rotationCycle[rotationIndex]
        let needs = ratioNeeds(label: label)

        // Get Open players
        var openLine: [Int] = []
        for i in 0..<min(needs.o, openCount) {
            openLine.append(((openCursor + i) % openCount) + 1)
        }

        // Get FMP players
        var fmpLine: [Int] = []
        for i in 0..<min(needs.f, fmpCount) {
            fmpLine.append(((fmpCursor + i) % fmpCount) + 1)
        }

        return "O: \(openLine.map(String.init).joined(separator: ",")) | F: \(fmpLine.map(String.init).joined(separator: ","))"
    }

    /// Suggested Open-line player numbers for the current point.
    func currentOpenNumbers() -> [Int] {
        guard useLineRolling && gameStarted && rotationIndex < rotationCycle.count else { return [] }
        let needs = ratioNeeds(label: rotationCycle[rotationIndex])
        return (0..<min(needs.o, openCount)).map { ((openCursor + $0) % openCount) + 1 }
    }

    /// Suggested FMP-line player numbers for the current point.
    func currentFmpNumbers() -> [Int] {
        guard useLineRolling && gameStarted && rotationIndex < rotationCycle.count else { return [] }
        let needs = ratioNeeds(label: rotationCycle[rotationIndex])
        return (0..<min(needs.f, fmpCount)).map { ((fmpCursor + $0) % fmpCount) + 1 }
    }

    /// Returns the current ratio label
    func currentRatioLabel() -> String {
        guard gameStarted && rotationIndex < rotationCycle.count else { return "" }
        return rotationCycle[rotationIndex]
    }

    /// Returns which team is receiving
    func receivingTeam() -> String {
        return pullingTeam == "a" ? "b" : "a"
    }

    // MARK: - History Functions

    /// Saves the current state to history
    private func saveHistory() {
        let snapshot = GameStateSnapshot(
            scoreA: scoreA,
            scoreB: scoreB,
            breaksA: breaksA,
            breaksB: breaksB,
            pullingTeam: pullingTeam,
            halftimeReached: halftimeReached,
            rotationIndex: rotationIndex,
            totalPoints: totalPoints,
            openCursor: openCursor,
            fmpCursor: fmpCursor
        )
        history.append(snapshot)
    }

    /// Undoes the last action
    func undo() {
        guard let last = history.popLast() else { return }

        scoreA = last.scoreA
        scoreB = last.scoreB
        breaksA = last.breaksA
        breaksB = last.breaksB
        pullingTeam = last.pullingTeam
        halftimeReached = last.halftimeReached
        rotationIndex = last.rotationIndex
        totalPoints = last.totalPoints
        openCursor = last.openCursor
        fmpCursor = last.fmpCursor

        // Clear any modals
        showHalftimeModal = false
        showWinnerModal = false
        winningTeam = ""
        undoneFinish = finishedAt ?? undoneFinish
        finishedAt = nil

        saveState()

        // Sync to iPhone
        WatchConnectivityManager.shared.sendGameState()
    }

    /// Returns true if undo is available
    func canUndo() -> Bool {
        return !history.isEmpty
    }

    // MARK: - Reset Function

    /// Resets the game back to setup
    func resetGame() {
        let endedGame = gameStartDate
        clearGame()
        WatchConnectivityManager.shared.sendGameReset(gameStartDate: endedGame)
    }

    /// Returns to setup and forgets the current game, without telling the other device.
    private func clearGame() {
        lastEndedGame = gameStartDate
        gameStarted = false
        scoreA = 0
        scoreB = 0
        breaksA = 0
        breaksB = 0
        pullingTeam = initialPuller
        halftimeReached = false
        rotationIndex = 0
        totalPoints = 0
        openCursor = 0
        fmpCursor = 0
        history = []
        showHalftimeModal = false
        showWinnerModal = false
        winningTeam = ""
        finishedAt = nil
        paletteIndex = Self.nextPaletteIndex()

        // Clear saved state
        clearSavedState()
    }

    /// Builds an immutable snapshot of the finished game for display/export.
    func makeSummary() -> GameSummary {
        let winner: String
        if winningTeam == "a" {
            winner = teamAName
        } else if winningTeam == "b" {
            winner = teamBName
        } else {
            winner = scoreA >= scoreB ? teamAName : teamBName  // fallback if winningTeam unset
        }
        return GameSummary(
            teamAName: teamAName, teamBName: teamBName,
            scoreA: scoreA, scoreB: scoreB,
            breaksA: breaksA, breaksB: breaksB,
            totalPoints: totalPoints,
            winnerName: winner,
            date: Date()
        )
    }

    // MARK: - Sync with the other device

    /// Start time of the last game that was reset on either device. A game's start time
    /// is synced, so it identifies the same game on both. Persisted because updates
    /// queued while a device was out of reach can arrive after a relaunch.
    private(set) var lastEndedGame: Date? {
        get { UserDefaults.standard.object(forKey: Self.lastEndedGameKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Self.lastEndedGameKey) }
    }

    private func isSameMoment(_ first: Date?, _ second: Date?) -> Bool {
        guard let first, let second else { return false }
        return abs(first.timeIntervalSince(second)) < 0.01
    }

    /// Start time, result and colors, added to each update so both devices show the same
    /// game time, finish screen and team colors.
    func timingPayload() -> [String: Any] {
        var payload: [String: Any] = [
            "gameStartDate": gameStartDate.timeIntervalSince1970,
            "winningTeam": winningTeam,
            "paletteIndex": paletteIndex
        ]
        if let finishedAt {
            payload["finishedAt"] = finishedAt.timeIntervalSince1970
        } else if let undoneFinish {
            payload["undoneFinish"] = undoneFinish.timeIntervalSince1970
        }
        return payload
    }

    /// Whether an update is for a game that has already been reset.
    func isUpdateForEndedGame(_ payload: [String: Any]) -> Bool {
        guard payload["gameStarted"] as? Bool == true else { return false }
        return isSameMoment(Self.date(payload["gameStartDate"]), lastEndedGame)
    }

    /// Whether an update from the other device should replace the state on this one.
    func shouldApplyUpdate(_ payload: [String: Any]) -> Bool {
        // A device on its setup screen must not wipe a game in progress here.
        // Ending a game is always sent as an explicit reset.
        guard payload["gameStarted"] as? Bool == true else { return !gameStarted }
        if isUpdateForEndedGame(payload) { return false }

        // Once finished, a late in-progress update must not reopen the same game,
        // unless the finish itself was undone on the other device.
        let finishedHere = gameStarted && finishedAt != nil
        if finishedHere && payload["finishedAt"] == nil
            && isSameMoment(Self.date(payload["gameStartDate"]), gameStartDate) {
            return isSameMoment(Self.date(payload["undoneFinish"]), finishedAt)
        }
        return true
    }

    /// Applies the start time, result and colors, then saves. Call after the other fields are updated.
    func applyRemoteTiming(_ payload: [String: Any]) {
        guard gameStarted else { return }
        if let startDate = Self.date(payload["gameStartDate"]) {
            if !isSameMoment(startDate, gameStartDate) {
                // Halftime and undo history belong to the previous game.
                showHalftimeModal = false
                history = []
            }
            gameStartDate = startDate
        }
        if let remotePalette = payload["paletteIndex"] as? Int {
            paletteIndex = remotePalette
            rememberPalette()
        }
        if let remoteFinish = Self.date(payload["finishedAt"]) {
            winningTeam = payload["winningTeam"] as? String ?? (scoreA >= scoreB ? "a" : "b")
            finishedAt = remoteFinish
            showHalftimeModal = false
            showWinnerModal = true
            clearSavedState()
        } else {
            winningTeam = ""
            finishedAt = nil
            showWinnerModal = false
            saveState()
        }
    }

    /// Ends the game that was reset on the other device. A different game here is left alone.
    func applyRemoteReset(gameStartDate endedGame: Date) {
        if gameStarted {
            guard isSameMoment(endedGame, gameStartDate) else { return }
            clearGame()
        } else {
            if isSameMoment(endedGame, Self.savedGame()?.gameStartDate) {
                clearSavedState()
            }
            lastEndedGame = endedGame
        }
    }

    private static func date(_ value: Any?) -> Date? {
        (value as? Double).map(Date.init(timeIntervalSince1970:))
    }

    private static func savedGame() -> SavedGameState? {
        UserDefaults.standard.data(forKey: savedGameKey)
            .flatMap { try? JSONDecoder().decode(SavedGameState.self, from: $0) }
    }

    // MARK: - Team colors

    /// The pair after the last one played on either device.
    private static func nextPaletteIndex() -> Int {
        guard let last = UserDefaults.standard.object(forKey: lastPaletteKey) as? Int else { return 0 }
        return TeamPalette.index(after: last)
    }

    private func rememberPalette() {
        UserDefaults.standard.set(paletteIndex, forKey: Self.lastPaletteKey)
    }

    // MARK: - Persistence Functions

    private static let savedGameKey = "savedGameState"
    private static let lastPaletteKey = "lastPaletteIndex"
    private static let lastEndedGameKey = "lastEndedGameStartDate"

    /// Saves the current game state to UserDefaults
    func saveState() {
        guard gameStarted else { return }

        let savedState = SavedGameState(
            teamAName: teamAName,
            teamBName: teamBName,
            scoreA: scoreA,
            scoreB: scoreB,
            breaksA: breaksA,
            breaksB: breaksB,
            pullingTeam: pullingTeam,
            initialPuller: initialPuller,
            rotationCycle: rotationCycle,
            rotationIndex: rotationIndex,
            rotationStart: rotationStart,
            useLineRolling: useLineRolling,
            openCount: openCount,
            fmpCount: fmpCount,
            openCursor: openCursor,
            fmpCursor: fmpCursor,
            targetPoints: targetPoints,
            totalPoints: totalPoints,
            halftimeReached: halftimeReached,
            halftimePending: showHalftimeModal,
            gameStartDate: gameStartDate,
            paletteIndex: paletteIndex,
            timestamp: Date()
        )

        if let encoded = try? JSONEncoder().encode(savedState) {
            UserDefaults.standard.set(encoded, forKey: Self.savedGameKey)
        }
    }

    /// Loads saved game state if available and not stale
    /// Returns true if state was restored, false otherwise
    func loadSavedState() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: Self.savedGameKey),
              let savedState = try? JSONDecoder().decode(SavedGameState.self, from: data) else {
            return false
        }

        // Check if saved state is stale (older than 24 hours)
        let hoursSinceLastSave = Date().timeIntervalSince(savedState.timestamp) / 3600
        if hoursSinceLastSave > 24 {
            clearSavedState()
            return false
        }

        // Restore state
        teamAName = savedState.teamAName
        teamBName = savedState.teamBName
        scoreA = savedState.scoreA
        scoreB = savedState.scoreB
        breaksA = savedState.breaksA
        breaksB = savedState.breaksB
        pullingTeam = savedState.pullingTeam
        initialPuller = savedState.initialPuller
        rotationCycle = savedState.rotationCycle
        rotationIndex = savedState.rotationIndex
        rotationStart = savedState.rotationStart
        useLineRolling = savedState.useLineRolling
        openCount = savedState.openCount
        fmpCount = savedState.fmpCount
        openCursor = savedState.openCursor
        fmpCursor = savedState.fmpCursor
        targetPoints = savedState.targetPoints
        totalPoints = savedState.totalPoints
        halftimeReached = savedState.halftimeReached
        showHalftimeModal = savedState.halftimePending ?? false
        // Earlier versions didn't save the start time; the last save is the closest we have.
        gameStartDate = savedState.gameStartDate ?? savedState.timestamp
        // They were all played in the first pair.
        paletteIndex = savedState.paletteIndex ?? 0
        finishedAt = nil
        gameStarted = true

        return true
    }

    /// Checks if there's a saved game available (and not stale)
    static func hasSavedGame() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: savedGameKey),
              let savedState = try? JSONDecoder().decode(SavedGameState.self, from: data) else {
            return false
        }

        // Check if stale
        let hoursSinceLastSave = Date().timeIntervalSince(savedState.timestamp) / 3600
        return hoursSinceLastSave <= 24
    }

    /// Clears saved game state
    func clearSavedState() {
        UserDefaults.standard.removeObject(forKey: Self.savedGameKey)
    }
}
