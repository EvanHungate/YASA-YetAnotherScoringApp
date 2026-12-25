//
//  TeamPalette.swift
//  YASA Watch App
//
//  The color pairs games are played in. The phone and Watch each have a copy; keep the
//  order the same in both, because the devices sync a pair by its position in the list.
//

import SwiftUI

struct TeamPalette {
    let name: String
    /// Team colors as 0xRRGGBB. Black text sits on these, so keep them bright.
    let a: UInt32
    let b: UInt32

    var teamA: Color { Self.color(a) }
    var teamB: Color { Self.color(b) }
    /// Darker edge along the bottom of each team's block.
    var teamALip: Color { Self.color(a, brightness: 0.8) }
    var teamBLip: Color { Self.color(b, brightness: 0.8) }

    static let all: [TeamPalette] = [
        TeamPalette(name: "Sunshine and raspberry", a: 0xFFC400, b: 0xFF3B5C),
        TeamPalette(name: "Sky and tangerine", a: 0x4CC9F0, b: 0xFF8A1F),
        TeamPalette(name: "Mint and violet", a: 0x5EEAB5, b: 0xB388FF),
        TeamPalette(name: "Lime and hot pink", a: 0xB9F227, b: 0xFF5FA2),
        TeamPalette(name: "Coral and teal", a: 0xFF7A66, b: 0x2ED3C6),
        TeamPalette(name: "Lilac and gold", a: 0xC4A7FF, b: 0xFFD23F),
        TeamPalette(name: "Peach and cornflower", a: 0xFFB38A, b: 0x5B9BFF),
        TeamPalette(name: "Aqua and scarlet", a: 0x3DE0E8, b: 0xFF5147),
        TeamPalette(name: "Emerald and cream", a: 0x27B35F, b: 0xFFF0C9),
        TeamPalette(name: "Magenta and ice", a: 0xF364E8, b: 0xC9F0FF),
        TeamPalette(name: "Orange and chalk", a: 0xFF7A1A, b: 0xF2F2F2),
        TeamPalette(name: "Azure and lemon", a: 0x4D94FF, b: 0xFFF04D),
        TeamPalette(name: "Blush and forest", a: 0xFFC9D2, b: 0x2FA866),
        TeamPalette(name: "Periwinkle and citrus", a: 0x8C9EFF, b: 0xD4F53C),
        TeamPalette(name: "Bubblegum and butter", a: 0xFF7CC4, b: 0xFFF3A3),
        TeamPalette(name: "Silver and crimson", a: 0xC9D1DB, b: 0xFF4259),
        TeamPalette(name: "Amber and purple", a: 0xFFA91F, b: 0xA774FF),
        TeamPalette(name: "Pistachio and rust", a: 0xBFE89A, b: 0xF0743A),
        TeamPalette(name: "Sand and ocean", a: 0xE8CFA0, b: 0x1FA8F0),
        TeamPalette(name: "Bronze and glacier", a: 0xD99A4E, b: 0x7DE3FF),
    ]

    /// Safe for any index, such as one from a version of the app with more pairs.
    static func at(_ index: Int) -> TeamPalette {
        all.indices.contains(index) ? all[index] : all[0]
    }

    /// Steps through every pair before repeating one. Skipping ahead by 7 keeps
    /// back-to-back games from looking alike.
    static func index(after index: Int) -> Int {
        (max(0, index) + 7) % all.count
    }

    private static func color(_ hex: UInt32, brightness: Double = 1) -> Color {
        func channel(_ shift: UInt32) -> Double {
            Double((hex >> shift) & 0xFF) / 255 * brightness
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
}
