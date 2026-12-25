//
//  BreakCelebration.swift
//  YASA Watch App
//
//  Full-screen celebration when a team scores while pulling. The phone and Watch each
//  have a copy; keep the two in step.
//

import SwiftUI

/// The scoring team's color bursts out of its block, "BREAK!" slams in with confetti,
/// then the color opens up to show the game again. Taps pass straight through.
/// Nothing is drawn, and nothing runs, between breaks.
struct BreakCelebrationView: View {
    let trigger: Int
    let teamName: String
    let color: Color
    let lip: Color
    let accent: Color
    /// Where the burst starts: the middle of the scoring team's block.
    let origin: UnitPoint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock: FrameClock?
    /// Drawn once ahead of time: outlining the text on every frame stalled the slam.
    @State private var title: CGImage?

    static let duration: TimeInterval = 1.5

    var body: some View {
        ZStack {
            if let clock {
                TimelineView(.animation) { timeline in
                    let time = clock.advance(to: timeline.date)
                    if reduceMotion {
                        stillBadge.opacity(fade(at: time))
                    } else {
                        Canvas { context, size in
                            draw(in: &context, size: size, time: time)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        #if os(watchOS)
        .sensoryFeedback(.success, trigger: trigger)
        #else
        .sensoryFeedback(.impact(weight: .heavy), trigger: trigger)
        #endif
        .onChange(of: teamName, initial: true) { _, _ in renderTitle() }
        .onChange(of: trigger) { _, _ in clock = FrameClock() }
        .task(id: clock.map(ObjectIdentifier.init)) {
            guard let clock else { return }
            // The limit covers frames stopping altogether, such as when the wrist drops.
            let limit = Date().addingTimeInterval(Self.duration * 2)
            while clock.elapsed < Self.duration && Date() < limit {
                try? await Task.sleep(for: .milliseconds(30))
                if Task.isCancelled { return }
            }
            self.clock = nil
        }
    }

    // MARK: - Reduce Motion

    private var stillBadge: some View {
        Text("BREAK!")
            .font(.system(size: 40, weight: .black).width(.condensed))
            .foregroundColor(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(color))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.black, lineWidth: 4))
    }

    private func fade(at time: TimeInterval) -> Double {
        min(ramp(time, 0, 0.2), 1 - ramp(time, 1.1, 1.4))
    }

    // MARK: - Drawing

    private static let impact: TimeInterval = 0.26
    private static let exit: TimeInterval = 1.08

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let burst = CGPoint(x: size.width * origin.x, y: size.height * origin.y)
        let reach = hypot(size.width, size.height) * 1.05

        // Color floods out from the block, then a hole opens from the middle.
        let flood = reach * easeOut(ramp(time, 0, 0.24))
        let hole = reach * easeIn(ramp(time, Self.exit, Self.duration - 0.04))
        var mask = Path()
        mask.addEllipse(in: square(at: burst, radius: flood))
        if hole > 0 { mask.addEllipse(in: square(at: center, radius: hole)) }

        var backdrop = context
        backdrop.clip(to: mask, style: FillStyle(eoFill: true))
        backdrop.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))
        backdrop.fill(rays(center: center, radius: reach, turn: time * 0.7), with: .color(lip))

        let sinceImpact = time - Self.impact
        guard sinceImpact > -0.16 else { return }

        // Shockwaves from the slam.
        for delay in [0.0, 0.1] {
            let wave = ramp(sinceImpact, delay, delay + 0.45)
            if wave > 0 && wave < 1 {
                context.stroke(
                    Path(ellipseIn: square(at: center, radius: reach * 0.6 * easeOut(wave))),
                    with: .color(.white.opacity(1 - wave)),
                    lineWidth: size.width * 0.07 * (1 - wave))
            }
        }

        drawConfetti(in: context, size: size, center: center, time: sinceImpact)
        drawTitle(in: context, size: size, center: center, time: sinceImpact)
    }

    private func drawConfetti(in context: GraphicsContext, size: CGSize, center: CGPoint, time: TimeInterval) {
        guard time > 0 else { return }
        let palette: [Color] = [.black, .white, accent]
        let opacity = 1 - ramp(time, 0.85, 1.15)
        for i in 0..<34 {
            let angle = Double(i) / 34 * 2 * .pi + noise(i, 1) * 0.4
            let speed = size.width * (0.9 + 1.5 * noise(i, 2))
            // Fast at first, slowed by drag, then pulled down.
            let travel = speed * (1 - exp(-3.2 * time)) / 3.2 * 1.9
            var piece = context
            piece.opacity = opacity
            piece.translateBy(
                x: center.x + cos(angle) * travel,
                y: center.y + sin(angle) * travel + size.width * 0.75 * time * time)
            piece.rotate(by: .radians(noise(i, 3) * 6 + time * (noise(i, 4) - 0.5) * 22))
            let side = size.width * (0.03 + 0.035 * noise(i, 5))
            piece.fill(
                Path(CGRect(x: -side / 2, y: -side / 2, width: side, height: side * (0.5 + 0.5 * noise(i, 6)))),
                with: .color(palette[i % palette.count]))
        }
    }

    private func drawTitle(in context: GraphicsContext, size: CGSize, center: CGPoint, time: TimeInterval) {
        guard let titleImage = self.title else { return }
        // Drops in from oversized, squashes on impact and wobbles to rest.
        let drop = ramp(time, -0.16, 0)
        let wobble = time > 0 ? exp(-7 * time) * cos(time * 32) : 0
        let leave = easeIn(ramp(time, Self.exit - Self.impact, Self.exit - Self.impact + 0.22))
        let scale = (3.4 - 2.4 * easeIn(drop)) * (1 - 0.16 * wobble) * (1 + 0.9 * leave)
        let shake = time > 0 ? size.width * 0.035 * exp(-8 * time) * sin(time * 60) : 0

        var title = context
        title.opacity = drop * (1 - leave)
        title.translateBy(x: center.x + shake, y: center.y)
        title.rotate(by: .degrees(-8 + 5 * wobble))
        title.scaleBy(x: scale, y: scale)

        let width = size.width * 0.94
        let height = width * CGFloat(titleImage.height) / CGFloat(titleImage.width)
        title.draw(
            Image(decorative: titleImage, scale: 1),
            in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
    }

    private func renderTitle() {
        let renderer = ImageRenderer(content: BreakTitle(teamName: teamName))
        renderer.scale = 3
        title = renderer.cgImage
    }

    private func rays(center: CGPoint, radius: CGFloat, turn: Double) -> Path {
        var path = Path()
        let count = 12
        for i in 0..<count {
            let from = Double(i) / Double(count) * 2 * .pi + turn
            let to = from + .pi / Double(count)
            path.move(to: center)
            path.addLine(to: CGPoint(x: center.x + cos(from) * radius, y: center.y + sin(from) * radius))
            path.addLine(to: CGPoint(x: center.x + cos(to) * radius, y: center.y + sin(to) * radius))
            path.closeSubpath()
        }
        return path
    }

    // MARK: - Timing helpers

    private func square(at point: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
    }

    /// 0 before `from`, 1 after `to`, linear in between.
    private func ramp(_ time: TimeInterval, _ from: TimeInterval, _ to: TimeInterval) -> Double {
        min(1, max(0, (time - from) / (to - from)))
    }

    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func easeIn(_ x: Double) -> Double { x * x * x }

    /// Repeatable 0..<1 value, so each piece of confetti keeps its path between frames.
    private func noise(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }
}

/// Animation time that waits out a slow frame instead of skipping past the slam.
private final class FrameClock {
    private(set) var elapsed: TimeInterval = 0
    private var last: Date?

    func advance(to date: Date) -> TimeInterval {
        if let last { elapsed += min(max(0, date.timeIntervalSince(last)), 1.0 / 24) }
        last = date
        return elapsed
    }
}

/// "BREAK!" with a solid outline and drop edge, over the team's name on a black tag.
private struct BreakTitle: View {
    let teamName: String

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                ForEach(0..<16, id: \.self) { step in
                    let around = Double(step) / 16 * 2 * .pi
                    word(.black).offset(x: cos(around) * 6, y: sin(around) * 6)
                }
                ForEach(1..<7, id: \.self) { step in
                    word(.black).offset(y: CGFloat(step) * 2 + 4)
                }
                word(.white)
            }
            Text(teamName.uppercased())
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 300)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 12).fill(.black))
        }
        .padding(16)
    }

    private func word(_ color: Color) -> some View {
        Text("BREAK!")
            .font(.system(size: 100, weight: .black).width(.condensed))
            .foregroundColor(color)
            .fixedSize()
    }
}
