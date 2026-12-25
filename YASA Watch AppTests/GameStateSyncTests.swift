//
//  GameStateSyncTests.swift
//  YASA Watch AppTests
//
//  How the phone and Watch agree on one score, including after time apart.
//  This file exists in both test targets; keep the two in step.
//

import XCTest
@testable import YASA_Watch_App

@MainActor
final class GameStateSyncTests: XCTestCase {

    override func setUp() async throws {
        clearSaved()
    }

    /// Both devices share one storage here, so clear it where that would matter.
    private func clearSaved() {
        for key in ["savedGameState", "lastEndedGameStartDate", "teamNames"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Two devices showing the same new game.
    private func pair(target: Int = 15) -> (phone: GameState, watch: GameState) {
        let phone = GameState(), watch = GameState()
        phone.device = "phone"
        watch.device = "watch"
        phone.targetPoints = target
        phone.startGame()
        _ = watch.receive(phone.syncPayload())
        return (phone, watch)
    }

    /// What a reconnect does: each device sends what it had, then answers what it got.
    private func reconnect(_ first: GameState, _ second: GameState) {
        let fromFirst = first.syncPayload(), fromSecond = second.syncPayload()
        let secondReplies = second.receive(fromFirst), firstReplies = first.receive(fromSecond)
        if case .state = secondReplies { _ = first.receive(second.syncPayload()) }
        if case .state = firstReplies { _ = second.receive(first.syncPayload()) }
    }

    private func assertScore(_ game: GameState, _ a: Int, _ b: Int, line: UInt = #line) {
        XCTAssertEqual([game.scoreA, game.scoreB], [a, b], line: line)
    }

    // MARK: - Reconnecting

    func testNewerScoreWinsWhicheverDeviceSendsFirst() {
        for watchFirst in [true, false] {
            let (phone, watch) = pair()
            watch.score(team: "a")
            watch.score(team: "a")
            if watchFirst { reconnect(watch, phone) } else { reconnect(phone, watch) }
            assertScore(phone, 2, 0)
            assertScore(watch, 2, 0)
            XCTAssertNil(phone.syncConflict)
            XCTAssertNil(watch.syncConflict)
        }
    }

    func testOldUpdateDeliveredLateIsIgnored() {
        let (phone, watch) = pair()
        watch.score(team: "a")
        let old = watch.syncPayload()
        watch.score(team: "b")
        _ = phone.receive(watch.syncPayload())
        _ = phone.receive(old)
        assertScore(phone, 1, 1)
    }

    func testSamePointEnteredOnBothDevicesCountsOnce() {
        let (phone, watch) = pair()
        phone.score(team: "a")
        watch.score(team: "a")
        reconnect(phone, watch)
        XCTAssertNil(phone.syncConflict)
        XCTAssertNil(watch.syncConflict)

        watch.score(team: "b")
        _ = phone.receive(watch.syncPayload())
        assertScore(phone, 1, 1)
    }

    func testDifferentPointsAskOnBothDevicesAndEitherAnswerSettlesIt() {
        for keepPhone in [true, false] {
            let (phone, watch) = pair()
            phone.score(team: "a")
            watch.score(team: "b")
            watch.score(team: "b")
            reconnect(phone, watch)
            assertScore(phone, 1, 0)
            assertScore(watch, 0, 2)
            XCTAssertEqual(phone.syncConflict?.remoteScore, "0–2")
            XCTAssertEqual(watch.syncConflict?.remoteScore, "1–0")

            phone.resolveConflict(keepingLocal: keepPhone)
            _ = watch.receive(phone.syncPayload())
            for game in [phone, watch] {
                assertScore(game, keepPhone ? 1 : 0, keepPhone ? 0 : 2)
                XCTAssertNil(game.syncConflict)
            }
            reconnect(phone, watch)
            XCTAssertNil(phone.syncConflict)
        }
    }

    func testTheNewerScoreIsOfferedFirstOnBothDevices() throws {
        let (phone, watch) = pair()
        phone.score(team: "a")
        watch.score(team: "b")
        phone.lastChanged = Date(timeIntervalSinceNow: -300)
        reconnect(phone, watch)

        let onPhone = phone.conflictChoices(try XCTUnwrap(phone.syncConflict))
        let onWatch = watch.conflictChoices(try XCTUnwrap(watch.syncConflict))
        XCTAssertEqual(onPhone.map(\.isLocal), [false, true])
        XCTAssertEqual(onWatch.map(\.isLocal), [true, false])
        XCTAssertTrue(onPhone[1].label.contains(phone.lastChanged.formatted(date: .omitted, time: .shortened)))
    }

    func testAConflictIsAnsweredOnlyOnce() {
        let (phone, watch) = pair()
        phone.score(team: "a")
        watch.score(team: "b")
        guard case .state = phone.receive(watch.syncPayload()) else { return XCTFail("should tell the Watch") }
        guard case .none = phone.receive(watch.syncPayload()) else { return XCTFail("would go back and forth") }
    }

    func testScoresAfterARelaunchAreComparedWithTheSavedGame() {
        let (phone, watch) = pair()
        let old = phone.syncPayload()
        watch.score(team: "a")

        let relaunched = GameState()
        relaunched.device = "watch"
        guard case .state = relaunched.receive(old) else { return XCTFail("should send the newer score") }
        assertScore(relaunched, 1, 0)
    }

    func testSeparateGamesWithPointsAsk() {
        let (phone, _) = pair()
        phone.score(team: "a")
        let (_, watch) = pair()
        watch.gameStartDate = phone.gameStartDate.addingTimeInterval(60)
        watch.score(team: "b")
        _ = phone.receive(watch.syncPayload())
        XCTAssertNotNil(phone.syncConflict)
    }

    func testNextGameReplacesAFinishedOne() {
        let (phone, _) = pair()
        phone.finishGame()
        let (_, watch) = pair()
        watch.gameStartDate = phone.gameStartDate.addingTimeInterval(60)
        watch.score(team: "b")
        _ = phone.receive(watch.syncPayload())
        assertScore(phone, 0, 1)
        XCTAssertFalse(phone.showWinnerModal)
    }

    // MARK: - Undo

    func testUndoRemovesOnlyTheLastPointWhoeverScoredIt() {
        let (phone, watch) = pair()
        phone.score(team: "a")
        _ = watch.receive(phone.syncPayload())
        for _ in 0..<3 { watch.score(team: "a") }
        _ = phone.receive(watch.syncPayload())

        phone.undo()
        _ = watch.receive(phone.syncPayload())
        assertScore(phone, 3, 0)
        assertScore(watch, 3, 0)
        XCTAssertEqual(watch.breaksA, 3)
    }

    // MARK: - Finishing and resetting

    func testFinishShowsTheResultAndClearsTheSavedGame() {
        let (phone, watch) = pair()
        watch.score(team: "b")
        watch.finishGame()
        _ = phone.receive(watch.syncPayload())

        XCTAssertTrue(phone.showWinnerModal)
        XCTAssertEqual(phone.winningTeam, "b")
        XCTAssertNotNil(phone.finishedAt)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testLateInProgressUpdateDoesNotReopenAFinishedGame() {
        let (phone, watch) = pair()
        let late = watch.syncPayload()
        phone.finishGame()
        _ = phone.receive(late)
        XCTAssertNotNil(phone.finishedAt)
    }

    func testUndoingTheWinningPointReopensTheGameOnTheOtherDevice() {
        let (phone, watch) = pair(target: 2)
        phone.score(team: "a")
        phone.continueFromHalftime()
        phone.score(team: "a")
        _ = watch.receive(phone.syncPayload())
        XCTAssertTrue(watch.showWinnerModal)

        phone.undo()
        _ = watch.receive(phone.syncPayload())
        XCTAssertFalse(watch.showWinnerModal)
        XCTAssertNil(watch.finishedAt)
    }

    func testRemoteResetReturnsToSetup() {
        let (game, _) = pair()
        game.score(team: "a")
        game.applyRemoteReset(gameStartDate: game.gameStartDate)

        XCTAssertFalse(game.gameStarted)
        XCTAssertEqual(game.scoreA, 0)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testResetOfAnOlderGameLeavesTheCurrentOneAlone() {
        let (game, _) = pair()
        game.applyRemoteReset(gameStartDate: game.gameStartDate.addingTimeInterval(-3600))
        XCTAssertTrue(game.gameStarted)
        XCTAssertTrue(GameState.hasSavedGame())
    }

    func testRemoteResetClearsAGameWaitingToBeResumed() {
        let startDate = pair().phone.gameStartDate
        let relaunched = GameState()
        relaunched.applyRemoteReset(gameStartDate: startDate)
        XCTAssertFalse(GameState.hasSavedGame())
    }

    func testLateUpdateDoesNotBringBackAResetGame() {
        let (phone, watch) = pair()
        let late = watch.syncPayload()
        phone.resetGame()
        guard case .reset = phone.receive(late) else { return XCTFail("should repeat the reset") }
        XCTAssertFalse(phone.gameStarted)
    }

    func testDeclinedResumeDoesNotComeBackFromTheOtherDevice() {
        let (_, watch) = pair()
        watch.score(team: "a")
        let relaunched = GameState()
        relaunched.discardSavedGame()
        guard case .reset = relaunched.receive(watch.syncPayload()) else { return XCTFail("should end it there too") }
        XCTAssertFalse(relaunched.gameStarted)
    }

    func testOtherDeviceOnSetupScreenDoesNotWipeTheGame() {
        let (phone, _) = pair()
        guard case .state = phone.receive(["gameStarted": false]) else { return XCTFail("should send the game") }
        XCTAssertTrue(phone.gameStarted)
    }

    func testRemoteScoresAndUndoAreSaved() {
        let (phone, watch) = pair()
        watch.score(team: "a")
        let update = watch.syncPayload()
        clearSaved()
        _ = phone.receive(update)

        let resumed = GameState()
        XCTAssertTrue(resumed.loadSavedState())
        assertScore(resumed, 1, 0)
        XCTAssertTrue(resumed.canUndo())
    }
}
