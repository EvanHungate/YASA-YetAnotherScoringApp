//
//  GameStatePersistenceTests.swift
//  YASA Watch AppTests
//
//  Saving, resuming and ending games. The phone and Watch each have their own copy of
//  GameState, so this file exists in both test targets; keep the two in step.
//

import XCTest
@testable import YASA_Watch_App

@MainActor
final class GameStatePersistenceTests: XCTestCase {

    override func setUp() async throws {
        for key in ["savedGameState", "lastEndedGameStartDate", "teamNames"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func startedGame(target: Int = 15) -> GameState {
        let game = GameState()
        game.targetPoints = target
        game.startGame()
        return game
    }

    /// What the app has after being closed and resumed.
    private func resumed() -> GameState? {
        let game = GameState()
        return game.loadSavedState() ? game : nil
    }

    // MARK: - Saving and resuming

    func testUndoIsSaved() {
        let game = startedGame()
        game.score(team: "a")
        game.score(team: "b")
        game.undo()

        let after = resumed()
        XCTAssertEqual(after?.scoreA, 1)
        XCTAssertEqual(after?.scoreB, 0)
        XCTAssertEqual(after?.totalPoints, 1)
        XCTAssertEqual(after?.pullingTeam, "a")
    }

    func testHalftimePointIsSavedAndResumesAtHalftime() {
        let game = startedGame(target: 3)
        game.score(team: "a")
        game.score(team: "a")
        XCTAssertTrue(game.showHalftimeModal)

        let after = resumed()
        XCTAssertEqual(after?.scoreA, 2)
        XCTAssertEqual(after?.halftimeReached, true)
        XCTAssertEqual(after?.showHalftimeModal, true)

        after?.continueFromHalftime()
        XCTAssertEqual(after?.pullingTeam, "b")
        XCTAssertEqual(resumed()?.showHalftimeModal, false)
    }

    func testUndoingTheHalftimePointIsSaved() {
        let game = startedGame(target: 3)
        game.score(team: "a")
        game.score(team: "a")
        game.undo()

        let after = resumed()
        XCTAssertEqual(after?.scoreA, 1)
        XCTAssertEqual(after?.halftimeReached, false)
        XCTAssertEqual(after?.showHalftimeModal, false)
    }

    func testGameTimeContinuesAfterResuming() {
        let game = startedGame()
        game.gameStartDate = Date().addingTimeInterval(-600)
        game.score(team: "a")

        let seconds = resumed()?.elapsedSeconds ?? 0
        XCTAssertTrue(seconds >= 600 && seconds <= 605, "elapsed was \(seconds)")
    }

    func testGameSavedByAnEarlierVersionStillLoads() throws {
        let game = startedGame()
        game.score(team: "a")
        let data = try XCTUnwrap(UserDefaults.standard.data(forKey: "savedGameState"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["halftimePending"] = nil
        json["gameStartDate"] = nil
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: json), forKey: "savedGameState")

        XCTAssertEqual(resumed()?.scoreA, 1)
    }

    func testWinningAtHalftimeFreezesTheClock() {
        let game = startedGame(target: 1)
        game.score(team: "a")
        game.continueFromHalftime()
        XCTAssertTrue(game.showWinnerModal)
        XCTAssertNotNil(game.finishedAt)
    }
}
