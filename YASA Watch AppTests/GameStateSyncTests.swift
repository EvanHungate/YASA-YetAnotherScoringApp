//
//  GameStateSyncTests.swift
//  YASA Watch AppTests
//
//  How one device reacts to a game finishing or being reset on the other.
//  This file exists in both test targets; keep the two in step.
//

import XCTest
@testable import YASA_Watch_App

@MainActor
final class GameStateSyncTests: XCTestCase {

    override func setUp() async throws {
        for key in ["savedGameState", "lastEndedGameStartDate", "teamNames"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func startedGame() -> GameState {
        let game = GameState()
        game.startGame()
        return game
    }

    private func payload(for game: GameState, finished: Bool = false) -> [String: Any] {
        var payload: [String: Any] = [
            "gameStarted": true,
            "gameStartDate": game.gameStartDate.timeIntervalSince1970,
            "winningTeam": finished ? "b" : ""
        ]
        if finished { payload["finishedAt"] = Date().timeIntervalSince1970 }
        return payload
    }

    func testRemoteFinishShowsTheResultAndClearsTheSavedGame() {
        let game = startedGame()
        game.applyRemoteTiming(payload(for: game, finished: true))

        XCTAssertTrue(game.showWinnerModal)
        XCTAssertEqual(game.winningTeam, "b")
        XCTAssertNotNil(game.finishedAt)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testLateInProgressUpdateDoesNotReopenAFinishedGame() {
        let game = startedGame()
        game.finishGame()
        XCTAssertFalse(game.shouldApplyUpdate(payload(for: game)))
    }

    func testUndoingTheWinningPointReopensTheGameOnTheOtherDevice() {
        let scorer = startedGame()
        scorer.targetPoints = 2
        scorer.score(team: "a")
        scorer.continueFromHalftime()
        scorer.score(team: "a")
        let finish = scorer.timingPayload().merging(["gameStarted": true]) { $1 }

        let other = startedGame()
        other.applyRemoteTiming(finish)
        XCTAssertTrue(other.showWinnerModal)

        scorer.undo()
        let undone = scorer.timingPayload().merging(["gameStarted": true]) { $1 }
        XCTAssertTrue(other.shouldApplyUpdate(undone))
        other.applyRemoteTiming(undone)
        XCTAssertFalse(other.showWinnerModal)
        XCTAssertNil(other.finishedAt)
    }

    func testRemoteResetReturnsToSetup() {
        let game = startedGame()
        game.score(team: "a")
        game.applyRemoteReset(gameStartDate: game.gameStartDate)

        XCTAssertFalse(game.gameStarted)
        XCTAssertEqual(game.scoreA, 0)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testResetOfAnOlderGameLeavesTheCurrentOneAlone() {
        let game = startedGame()
        game.applyRemoteReset(gameStartDate: game.gameStartDate.addingTimeInterval(-3600))
        XCTAssertTrue(game.gameStarted)
        XCTAssertTrue(GameState.hasSavedGame())
    }

    func testRemoteResetClearsAGameWaitingToBeResumed() {
        let startDate = startedGame().gameStartDate
        let relaunched = GameState()
        relaunched.applyRemoteReset(gameStartDate: startDate)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testLateUpdateDoesNotBringBackAResetGame() {
        let game = startedGame()
        let late = payload(for: game)
        game.resetGame()
        XCTAssertTrue(game.isUpdateForEndedGame(late))
        XCTAssertFalse(game.shouldApplyUpdate(late))
    }

    func testOtherDeviceOnSetupScreenDoesNotWipeTheGame() {
        let game = startedGame()
        XCTAssertFalse(game.shouldApplyUpdate(["gameStarted": false]))
    }

    func testRemoteScoresAreSaved() {
        let game = startedGame()
        game.scoreA = 4
        game.applyRemoteTiming(payload(for: game))

        let resumed = GameState()
        XCTAssertTrue(resumed.loadSavedState())
        XCTAssertEqual(resumed.scoreA, 4)
    }
}
