//
//  SetupView.swift
//  YASA Watch App
//
//  Setup screen for configuring game settings
//

import SwiftUI

struct SetupView: View {
    @ObservedObject var gameState: GameState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("New Game")
                    .font(YASAFont.display(22))
                    .foregroundColor(.white)
                    .padding(.top, 2)

                teamNameField(name: "Team A", text: $gameState.teamAName, dot: gameState.palette.teamA)
                teamNameField(name: "Team B", text: $gameState.teamBName, dot: gameState.palette.teamB)

                sectionLabel("WHO PULLS FIRST?")
                HStack(spacing: 6) {
                    segmentButton(title: gameState.teamAName, isSelected: gameState.initialPuller == "a", fill: gameState.palette.teamA) {
                        gameState.initialPuller = "a"
                    }
                    segmentButton(title: gameState.teamBName, isSelected: gameState.initialPuller == "b", fill: gameState.palette.teamB) {
                        gameState.initialPuller = "b"
                    }
                }

                sectionLabel("STARTING RATIO")
                HStack(spacing: 6) {
                    segmentButton(title: "Open", isSelected: gameState.rotationStart == "O", fill: YASAColor.primary) {
                        gameState.rotationStart = "O"
                    }
                    segmentButton(title: "FMP", isSelected: gameState.rotationStart == "F", fill: YASAColor.primary) {
                        gameState.rotationStart = "F"
                    }
                }

                sectionLabel("GAME TO")
                stepperRow(value: $gameState.targetPoints, range: 1...30)

                HStack {
                    Text("Line Roll")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Toggle("", isOn: $gameState.useLineRolling)
                        .labelsHidden()
                        .tint(YASAColor.primary)
                }
                .padding(.top, 2)

                if gameState.useLineRolling {
                    sectionLabel("OPEN PLAYERS")
                    stepperRow(value: $gameState.openCount, range: 1...14)

                    sectionLabel("FMP PLAYERS")
                    stepperRow(value: $gameState.fmpCount, range: 1...14)
                }

                Button {
                    gameState.startGame()
                } label: {
                    Text("Start Game")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(ChunkyCapsuleButtonStyle(fill: YASAColor.primary, lip: YASAColor.primaryLip))
                .padding(.top, 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(YASAColor.screenBlack)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .tracking(0.5)
            .foregroundColor(YASAColor.textMuted)
            .padding(.top, 4)
    }

    private func teamNameField(name: String, text: Binding<String>, dot: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 11, height: 11)
            TextField(name, text: text)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
    }

    private func segmentButton(title: String, isSelected: Bool, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(isSelected ? (fill == YASAColor.primary ? .white : .black) : YASAColor.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
                .padding(.vertical, 11)
        }
        .buttonStyle(FlatChipButtonStyle(fill: isSelected ? fill : YASAColor.inactiveSegment))
    }

    private func stepperRow(value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        HStack(spacing: 6) {
            Button {
                if value.wrappedValue > range.lowerBound { value.wrappedValue -= 1 }
            } label: {
                Text("–").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
                    .frame(width: 40, height: 40)
            }.buttonStyle(CircleControlButtonStyle())

            Text("\(value.wrappedValue)")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)

            Button {
                if value.wrappedValue < range.upperBound { value.wrappedValue += 1 }
            } label: {
                Text("+").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
                    .frame(width: 40, height: 40)
            }.buttonStyle(CircleControlButtonStyle())
        }
    }
}

#Preview {
    SetupView(gameState: GameState())
}
