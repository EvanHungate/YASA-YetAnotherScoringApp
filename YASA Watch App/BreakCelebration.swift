//
//  BreakCelebration.swift
//  YASA Watch App
//
//  When a team scores while pulling, its card grows and squashes the other team's, with
//  BREAK across it. Then the word shrinks away, both cards spring back and the new break
//  count pops in. The phone and Watch each have a copy; keep the two in step.
//

import SwiftUI
import Combine

/// Runs the shove. `GameView` sizes the cards from `push`.
@MainActor
final class BreakShove: ObservableObject {
    enum Word { case hidden, shown, leaving }

    /// The team whose card is growing.
    @Published private(set) var team = "a"
    /// 0 at rest, 1 when the other card is fully squashed. Overshoots a little on the way back.
    @Published private(set) var push: CGFloat = 0
    @Published private(set) var word = Word.hidden

    private var run: Task<Void, Never>?

    func play(team: String, reduceMotion: Bool) {
        run?.cancel()
        // Start clean if the last one was cut short.
        push = 0
        word = .hidden
        self.team = team
        run = Task {
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.2)) { word = .shown }
                guard await pause(1.0) else { return }
                withAnimation(.easeIn(duration: 0.25)) { word = .hidden }
                return
            }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) {
                push = 1
                word = .shown
            }
            guard await pause(0.95) else { return }
            withAnimation(.easeIn(duration: 0.2)) { word = .leaving }
            guard await pause(0.12) else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { push = 0 }
            guard await pause(0.12) else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { word = .hidden }
        }
    }

    /// How far this team's card is from its normal size: 1 fully grown, -1 fully squashed.
    func push(for team: String) -> CGFloat {
        team == self.team ? push : -push
    }

    func word(for team: String) -> Word {
        team == self.team ? word : .hidden
    }

    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

/// BREAK, across the top of the growing card, clear of the score.
struct BreakWordView: View {
    let word: BreakShove.Word
    let size: CGFloat
    /// Distance from the top of the card.
    let top: CGFloat

    var body: some View {
        Text("BREAK")
            .font(.system(size: size, weight: .black, design: .rounded))
            .foregroundColor(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .scaleEffect(word == .shown ? 1 : 0.5)
            .opacity(word == .shown ? 1 : 0)
            .padding(.top, top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
