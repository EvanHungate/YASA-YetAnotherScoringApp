//
//  TeamPaletteTests.swift
//  YASA Watch AppTests
//
//  Each game's team colors. This file exists in both test targets; keep the two in step.
//

import XCTest
@testable import YASA_Watch_App

@MainActor
final class TeamPaletteTests: XCTestCase {

    override func setUp() async throws {
        for key in ["savedGameState", "lastEndedGameStartDate", "teamNames", "lastPaletteIndex"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func testEveryPairIsPlayedOnceBeforeAnyRepeats() {
        let game = GameState()
        var played: [Int] = []
        for _ in TeamPalette.all {
            game.startGame()
            played.append(game.paletteIndex)
            game.resetGame()
        }
        XCTAssertEqual(TeamPalette.all.count, 20)
        XCTAssertEqual(Set(played).count, 20)
    }

    func testNextGameAfterARelaunchGetsNewColors() {
        let first = GameState()
        first.startGame()
        XCTAssertNotEqual(GameState().paletteIndex, first.paletteIndex)
    }

    func testResumedGameKeepsItsColors() {
        let game = GameState()
        game.startGame()
        game.resetGame()
        game.startGame()

        let resumed = GameState()
        XCTAssertTrue(resumed.loadSavedState())
        XCTAssertEqual(resumed.paletteIndex, game.paletteIndex)
    }

    func testOtherDeviceTakesTheGamesColorsAndMovesOnFromThem() {
        let other = GameState()
        other.startGame()
        var payload = other.syncPayload()
        payload["paletteIndex"] = 12
        payload["edits"] = other.edits.merging(["other device": 1]) { $1 }
        _ = other.receive(payload)
        XCTAssertEqual(other.paletteIndex, 12)

        other.resetGame()
        XCTAssertEqual(other.paletteIndex, TeamPalette.index(after: 12))
    }

    func testUnknownPairFallsBackToTheFirst() {
        XCTAssertEqual(TeamPalette.at(99).name, TeamPalette.all[0].name)
        XCTAssertEqual(TeamPalette.at(-1).name, TeamPalette.all[0].name)
    }

    func testBlackTextIsReadableOnEveryColor() {
        for palette in TeamPalette.all {
            for hex in [palette.a, palette.b] {
                // WCAG contrast against black; 4.5 is the minimum for normal text.
                let channels = [16, 8, 0].map { shift -> Double in
                    let value = Double((hex >> UInt32(shift)) & 0xFF) / 255
                    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
                }
                let light = 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
                XCTAssertGreaterThan((light + 0.05) / 0.05, 5.5, palette.name)
            }
        }
    }
}
