//
//  GameView.swift
//  YASA Watch App
//
//  Main game screen with scoring buttons
//

import SwiftUI

struct GameView: View {
    @ObservedObject var gameState: GameState

    @State private var frontTeam = "a"

    var body: some View {
        ZStack {
            VStack(spacing: 4) {
                // Shares the clock's row, so the scores get the rest of the screen.
                HStack {
                    RatioRollText(label: gameState.currentRatioLabel(), size: 20, color: .white)
                    Spacer()
                }
                .padding(.leading, 20)
                .frame(height: 36, alignment: .bottom)

                GeometryReader { proxy in
                    // On the smallest watches the line roll needs the break count's space.
                    // Controls still shows it.
                    let showBreaks = !gameState.useLineRolling || proxy.size.height >= 165
                    HStack(spacing: 5) {
                        teamBlock(team: "a", name: gameState.teamAName, score: gameState.scoreA,
                                  breaks: gameState.breaksA, isPulling: gameState.pullingTeam == "a",
                                  fill: gameState.palette.teamA, lip: gameState.palette.teamALip, showLineRoll: true, showBreaks: showBreaks)
                        teamBlock(team: "b", name: gameState.teamBName, score: gameState.scoreB,
                                  breaks: gameState.breaksB, isPulling: gameState.pullingTeam == "b",
                                  fill: gameState.palette.teamB, lip: gameState.palette.teamBLip, showLineRoll: false, showBreaks: showBreaks)
                    }
                }
                .padding(.horizontal, 4)
                // Leaves room for the page dots.
                .padding(.bottom, 14)
            }
            .ignoresSafeArea()
            .background(YASAColor.screenBlack)

            if gameState.showHalftimeModal {
                halftimeOverlay
            }
        }
        .onChange(of: gameState.breakTriggerA) { _, _ in frontTeam = "a" }
        .onChange(of: gameState.breakTriggerB) { _, _ in frontTeam = "b" }
    }

    private func teamBlock(
        team: String, name: String, score: Int, breaks: Int,
        isPulling: Bool, fill: Color, lip: Color, showLineRoll: Bool, showBreaks: Bool
    ) -> some View {
        Button {
            gameState.score(team: team)
        } label: {
            cardFace(name: name, score: score, breaks: breaks, isPulling: isPulling, fill: fill, lip: lip,
                     showLineRoll: showLineRoll, showBreaks: showBreaks)
                .overlay {
                    CardBreakView(
                        trigger: team == "a" ? gameState.breakTriggerA : gameState.breakTriggerB,
                        cornerRadius: 18,
                        confetti: [team == "a" ? gameState.palette.teamB : gameState.palette.teamA, .white, .black]
                    ) {
                        // A break is always one point, scored by the team that was pulling.
                        cardFace(name: name, score: max(0, score - 1), breaks: max(0, breaks - 1), isPulling: true, fill: fill, lip: lip,
                                 showLineRoll: showLineRoll, showBreaks: showBreaks)
                    }
                }
        }
        .buttonStyle(PressDownButtonStyle())
        .accessibilityLabel("\(name), \(score), \(isPulling ? "pulling" : "receiving"), \(breaks) break\(breaks == 1 ? "" : "s")")
        // Falling pieces pass in front of the other team's block.
        .zIndex(frontTeam == team ? 1 : 0)
    }

    private func cardFace(
        name: String, score: Int, breaks: Int, isPulling: Bool,
        fill: Color, lip: Color, showLineRoll: Bool, showBreaks: Bool
    ) -> some View {
        let showsLine = showLineRoll && gameState.useLineRolling
        return VStack(spacing: 0) {
            Text(name)
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundColor(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            // Only one team pulls, so an empty space means receiving.
            Text("PULL")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundColor(fill)
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .background(Capsule().fill(.black))
                .opacity(isPulling ? 1 : 0)
                .padding(.top, 3)

            Spacer(minLength: 0)
            ScorePopText(value: score, size: showsLine ? 58 : 76, color: .black)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Spacer(minLength: 0)

            if showsLine {
                lineRollLabel(prefix: "O", numbers: gameState.currentOpenNumbers())
                lineRollLabel(prefix: "F", numbers: gameState.currentFmpNumbers())
            }

            if showBreaks {
                Text("\(breaks) BREAK\(breaks == 1 ? "" : "S")")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundColor(.black.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 9)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(lip)
                RoundedRectangle(cornerRadius: 18).fill(fill).padding(.bottom, 6)
            }
        )
    }

    private func lineRollLabel(prefix: String, numbers: [Int]) -> some View {
        Text(numbers.isEmpty ? "" : "\(prefix) \(numbers.map(String.init).joined(separator: " "))")
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundColor(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var halftimeOverlay: some View {
        VStack(spacing: 6) {
            Text("HALFTIME")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .tracking(2.2)
                .foregroundColor(YASAColor.textMuted)
            Text("\(gameState.scoreA) – \(gameState.scoreB)")
                .font(YASAFont.display(50))
                .foregroundColor(.white)
            Text("\(nextPullerName) pulls next")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(Color(white: 0.8))
            Button {
                gameState.continueFromHalftime()
            } label: {
                Text("Start 2nd Half")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(ChunkyCapsuleButtonStyle(fill: YASAColor.primary, lip: YASAColor.primaryLip))
            .padding(.top, 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(YASAColor.surfaceBlack)
        .transition(.opacity)
    }

    private var nextPullerName: String {
        gameState.initialPuller == "a" ? gameState.teamBName : gameState.teamAName
    }
}

#Preview {
    let gameState = GameState()
    gameState.gameStarted = true
    gameState.rotationCycle = ["O2", "F1", "F2", "O1"]
    return GameView(gameState: gameState)
}
