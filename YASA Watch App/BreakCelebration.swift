//
//  BreakCelebration.swift
//  YASA Watch App
//
//  The scorecard cracks and falls away when a team scores while pulling. The phone and
//  Watch each have a copy; keep the two in step.
//

import SwiftUI

/// Sits on top of a team's block. On a break it shows the block as it was before the
/// point, cracks it, and lets the pieces fall to uncover the new score underneath, with
/// a little confetti. Taps pass straight through, and nothing is drawn between breaks.
struct CardBreakView<Face: View>: View {
    let trigger: Int
    let cornerRadius: CGFloat
    let confetti: [Color]
    /// The block with the score it had before the break.
    @ViewBuilder let face: Face

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock: FrameClock?

    private let duration: TimeInterval = 1.5
    /// When the cracked card comes apart.
    private let split: TimeInterval = 0.3

    var body: some View {
        GeometryReader { proxy in
            if let clock {
                let card = proxy.size
                // Room for pieces to leave the card.
                let margin = card.width * 0.3
                TimelineView(.animation) { timeline in
                    let time = clock.advance(to: timeline.date)
                    Canvas { context, _ in
                        guard let old = context.resolveSymbol(id: 0) else { return }
                        context.translateBy(x: margin, y: margin)
                        draw(old, in: context, card: card, time: time)
                    } symbols: {
                        face.frame(width: card.width, height: card.height).tag(0)
                    }
                }
                .padding(-margin)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        #if os(watchOS)
        .sensoryFeedback(.success, trigger: trigger)
        #else
        .sensoryFeedback(.impact(weight: .medium), trigger: trigger)
        #endif
        .onChange(of: trigger) { _, _ in clock = FrameClock() }
        .task(id: clock.map(ObjectIdentifier.init)) {
            guard let clock else { return }
            // The limit covers frames stopping altogether, such as when the wrist drops.
            let limit = Date().addingTimeInterval(duration * 2)
            while clock.elapsed < duration && Date() < limit {
                try? await Task.sleep(for: .milliseconds(30))
                if Task.isCancelled { return }
            }
            self.clock = nil
        }
    }

    // MARK: - Drawing

    private func draw(_ old: GraphicsContext.ResolvedSymbol, in context: GraphicsContext, card: CGSize, time: TimeInterval) {
        let bounds = CGRect(origin: .zero, size: card)
        if reduceMotion {
            var fading = context
            fading.opacity = 1 - ramp(time, 0, 0.4)
            fading.draw(old, in: bounds)
            return
        }

        let cracks = Cracks(card: card, seed: trigger)
        if time < split {
            // The hit: a small shake while the cracks run out to the edges.
            var shaken = context
            shaken.translateBy(x: card.width * 0.02 * exp(-9 * time) * sin(time * 55), y: 0)
            shaken.draw(old, in: bounds)
            shaken.clip(to: Path(roundedRect: bounds, cornerRadius: cornerRadius))
            let grown = hypot(card.width, card.height) * easeOut(ramp(time, 0, 0.18))
            shaken.clip(to: Path(ellipseIn: CGRect(
                x: cracks.center.x - grown, y: cracks.center.y - grown, width: grown * 2, height: grown * 2)))
            shaken.stroke(
                cracks.lines,
                with: .color(.black.opacity(0.75 * ramp(time, 0, 0.05))),
                style: StrokeStyle(lineWidth: max(1.5, card.width * 0.012), lineCap: .round, lineJoin: .round))
        } else {
            for (index, shard) in cracks.shards.enumerated() {
                drawShard(shard, index: index, old: old, in: context, card: card, time: time - split)
            }
        }

        // A soft ring spreads from where the card was hit.
        let ring = ramp(time, 0, 0.45)
        if ring < 1 {
            let radius = card.width * 0.62 * easeOut(ring)
            context.stroke(
                Path(ellipseIn: CGRect(
                    x: cracks.center.x - radius, y: cracks.center.y - radius,
                    width: radius * 2, height: radius * 2)),
                with: .color(.white.opacity(0.7 * (1 - ring))),
                lineWidth: card.width * 0.05 * (1 - ring))
        }

        drawConfetti(in: context, card: card, from: cracks.center, time: time - split)
    }

    private func drawShard(
        _ shard: Cracks.Shard, index: Int, old: GraphicsContext.ResolvedSymbol,
        in context: GraphicsContext, card: CGSize, time: TimeInterval
    ) {
        // Pieces near the hit go first.
        let own = max(0, time - (shard.isOuter ? 0.1 : 0) - 0.08 * noise(index, 11))
        let fade = 1 - ramp(own, 0.28, 0.6)
        guard fade > 0 else { return }

        let push = card.width * 0.22 * easeOut(ramp(own, 0, 0.8))
        var piece = context
        piece.opacity = fade
        piece.translateBy(
            x: shard.center.x + shard.direction.dx * push,
            y: shard.center.y + shard.direction.dy * push + card.width * 0.75 * own * own)
        piece.rotate(by: .degrees((noise(index, 12) - 0.5) * 70 * own))
        let scale = 1 - 0.15 * ramp(own, 0, 0.8)
        piece.scaleBy(x: scale, y: scale)
        piece.translateBy(x: -shard.center.x, y: -shard.center.y)
        // Pieces are cut past the card's edge, so trim them to its shape too.
        piece.clip(to: Path(roundedRect: CGRect(origin: .zero, size: card), cornerRadius: cornerRadius))
        piece.clip(to: shard.path)
        piece.draw(old, in: CGRect(origin: .zero, size: card))
        // Shade and outline the pieces so they stand out from the new card behind them.
        piece.fill(shard.path, with: .color(.black.opacity(0.28 * ramp(own, 0, 0.12))))
        piece.stroke(shard.path, with: .color(.black.opacity(0.75)), lineWidth: max(1.5, card.width * 0.014))
    }

    private func drawConfetti(in context: GraphicsContext, card: CGSize, from center: CGPoint, time: TimeInterval) {
        guard time > 0 else { return }
        let fade = 1 - ramp(time, 0.75, 1.2)
        for index in 0..<22 {
            // Tossed up and out, then drifting down.
            let angle = -.pi / 2 + (noise(index, 1) - 0.5) * 2.9
            let reach = card.width * (0.4 + 0.55 * noise(index, 2)) * (1 - exp(-5 * time))
            var piece = context
            piece.opacity = fade
            piece.translateBy(
                x: center.x + cos(angle) * reach,
                y: center.y + sin(angle) * reach + card.width * 0.42 * time * time)
            piece.rotate(by: .radians(noise(index, 3) * 6 + (noise(index, 4) - 0.5) * 9 * time))
            let side = card.width * (0.05 + 0.035 * noise(index, 5))
            piece.fill(
                Path(CGRect(x: -side / 2, y: -side / 2, width: side, height: side * (0.45 + 0.5 * noise(index, 6)))),
                with: .color(confetti[index % confetti.count]))
        }
    }

    /// 0 before `from`, 1 after `to`, linear in between.
    private func ramp(_ time: TimeInterval, _ from: TimeInterval, _ to: TimeInterval) -> Double {
        min(1, max(0, (time - from) / (to - from)))
    }

    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
}

/// Splits a card into pieces around a point near its middle.
private struct Cracks {
    struct Shard {
        let path: Path
        let center: CGPoint
        let direction: CGVector
        let isOuter: Bool
    }

    let center: CGPoint
    private(set) var lines = Path()
    private(set) var shards: [Shard] = []

    init(card: CGSize, seed: Int) {
        let hit = CGPoint(
            x: card.width * (0.42 + 0.16 * noise(seed, 21)),
            y: card.height * (0.44 + 0.12 * noise(seed, 22)))
        center = hit

        // Each crack runs from the hit through a kink, then past the edge.
        let count = 8
        let far = hypot(card.width, card.height)
        var kinks: [CGPoint] = []
        var ends: [CGPoint] = []
        for i in 0..<count {
            let angle = (Double(i) + 0.55 * noise(i + seed * 31, 23)) / Double(count) * 2 * .pi
            let bend = angle + (noise(i + seed * 31, 24) - 0.5) * 0.45
            let near = 0.24 + 0.1 * noise(i + seed * 31, 25)
            let kink = CGPoint(x: hit.x + cos(angle) * card.width * near, y: hit.y + sin(angle) * card.width * near)
            kinks.append(kink)
            ends.append(CGPoint(x: kink.x + cos(bend) * far, y: kink.y + sin(bend) * far))
        }
        for i in 0..<count {
            let next = (i + 1) % count
            lines.move(to: hit)
            lines.addLine(to: kinks[i])
            lines.addLine(to: ends[i])
            lines.move(to: kinks[i])
            lines.addLine(to: kinks[next])

            add([hit, kinks[i], kinks[next]], isOuter: false, card: card)
            add([kinks[i], ends[i], ends[next], kinks[next]], isOuter: true, card: card)
        }
    }

    private mutating func add(_ points: [CGPoint], isOuter: Bool, card: CGSize) {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        // Turn each piece about the part of it that's on the card.
        let visible = path.boundingRect.intersection(CGRect(origin: .zero, size: card))
        let middle = visible.isNull ? points[0] : CGPoint(x: visible.midX, y: visible.midY)
        let away = CGVector(dx: middle.x - center.x, dy: middle.y - center.y)
        let length = max(1, hypot(away.dx, away.dy))
        shards.append(Shard(
            path: path, center: middle,
            direction: CGVector(dx: away.dx / length, dy: away.dy / length), isOuter: isOuter))
    }
}

/// Repeatable 0..<1 value, so each piece keeps its path between frames.
private func noise(_ index: Int, _ salt: Int) -> Double {
    let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return value - value.rounded(.down)
}

/// Animation time that waits out a slow frame instead of skipping ahead.
private final class FrameClock {
    private(set) var elapsed: TimeInterval = 0
    private var last: Date?

    func advance(to date: Date) -> TimeInterval {
        if let last { elapsed += min(max(0, date.timeIntervalSince(last)), 1.0 / 24) }
        last = date
        return elapsed
    }
}
