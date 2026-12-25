//
//  YASADesign.swift
//  YASA Watch App
//
//  Shared design tokens for the "life-counter" scoring UI redesign.
//

import SwiftUI

enum YASAColor {
    static let teamA = Color(red: 1.00, green: 0.769, blue: 0.0)        // #FFC400
    static let teamALip = Color(red: 0.824, green: 0.624, blue: 0.0)    // #D29F00
    static let teamB = Color(red: 1.00, green: 0.231, blue: 0.361)      // #FF3B5C
    static let teamBLip = Color(red: 0.820, green: 0.122, blue: 0.243)  // #D11F3E
    static let primary = Color(red: 0.184, green: 0.420, blue: 1.0)     // #2F6BFF
    static let primaryLip = Color(red: 0.118, green: 0.286, blue: 0.753) // #1E49C0
    static let connectionDot = Color(red: 0.204, green: 0.827, blue: 0.604) // #34D39A
    static let screenBlack = Color.black
    static let surfaceBlack = Color(red: 0.039, green: 0.039, blue: 0.039) // #0A0A0A
    static let cardFill = Color(red: 0.086, green: 0.086, blue: 0.086)     // #161616
    static let controlFill = Color(red: 0.165, green: 0.165, blue: 0.165)  // #2A2A2A
    static let inactiveSegment = Color(red: 0.094, green: 0.094, blue: 0.094) // #181818
    static let divider = Color(red: 0.149, green: 0.149, blue: 0.149)      // #262626
    static let textMuted = Color(white: 0.68)
    static let textDim = Color(white: 0.75)
    static let disabled = Color(red: 0.333, green: 0.333, blue: 0.333)     // #555555
}

enum YASAFont {
    static func display(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Score number that "pops" whenever its value changes.
struct ScorePopText: View {
    let value: Int
    let size: CGFloat
    let color: Color

    @State private var scale: CGFloat = 1

    var body: some View {
        Text("\(value)")
            .font(YASAFont.display(size))
            .foregroundColor(color)
            .monospacedDigit()
            .scaleEffect(scale)
            .onChange(of: value) { _, _ in
                scale = 0.55
                withAnimation(.interpolatingSpring(stiffness: 230, damping: 14)) {
                    scale = 1.0
                }
            }
    }
}

/// Rolls a label up from below on change, matching the ratio readout motion.
struct RatioRollText: View {
    let label: String
    let size: CGFloat
    let color: Color

    var body: some View {
        Text(label)
            .font(YASAFont.display(size))
            .foregroundColor(color)
            .id(label)
            .transition(.asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .opacity
            ))
            .animation(.timingCurve(0.3, 1.35, 0.5, 1, duration: 0.42), value: label)
    }
}

/// Translates the block down on press to compress its bottom "lip".
struct PressDownButtonStyle: ButtonStyle {
    var distance: CGFloat = 4
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? distance : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A chunky button with a darker bottom lip that compresses on press.
struct ChunkyCapsuleButtonStyle: ButtonStyle {
    var fill: Color
    var lip: Color
    var radius: CGFloat = 11
    var lipHeight: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius).fill(lip)
                    RoundedRectangle(cornerRadius: radius)
                        .fill(fill)
                        .padding(.bottom, configuration.isPressed ? 0 : lipHeight)
                }
            )
            .offset(y: configuration.isPressed ? lipHeight : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A small round +/− control button that scales down on press.
struct CircleControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Circle().fill(YASAColor.controlFill))
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
