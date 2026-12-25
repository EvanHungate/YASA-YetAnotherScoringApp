# YASA: Yet Another Scoring App

Keep score of an ultimate frisbee game from your iPhone or Apple Watch. The two stay in sync, so you can tap in a point on either one.

![The score on iPhone, a break on Apple Watch, and the Watch score screen](docs/screenshots.png)

## What it does

- **One tap per point.** Tap a team's card when it scores.
- **Breaks.** YASA knows who is pulling, so it counts breaks for you and plays an animation when one happens.
- **Gender ratio.** Pick Open 4:3 or FMP 4:3 to start, and the ratio for each point follows (O2, F1, F2, O1, then repeats).
- **Line roll.** Optionally track who's on next. Set how many open and FMP players you have, and YASA shows the numbers for each line.
- **Halftime and finish.** Halftime comes up when a team reaches half the target score. The game ends at the target, or when you finish it.
- **Undo and fixes.** Undo the last point, or correct the score, breaks, pull and ratio in Controls.
- **Resume.** A game in progress is saved, so you can pick it up again if the app closes.
- **New colors every game.** 20 color pairs, and none repeats until all of them have been used.

## Build it

You need Xcode with the iOS 26.2 and watchOS 26.2 SDKs or later.

1. Open `YASA.xcodeproj`.
2. Pick the `YASA` scheme and an iPhone, then run. The Watch app is included.
3. To run on your own devices, choose your team under Signing & Capabilities.

## Find your way around

| Folder | What's in it |
| --- | --- |
| `YASA` | iPhone app |
| `YASA Watch App` | Apple Watch app |
| `YASATests`, `YASA Watch AppTests` | Unit tests |

The two apps keep their own copies of some files, such as `GameState.swift`, `TeamPalette.swift` and `BreakCelebration.swift`. When you change one, change the other to match.

Run the two test suites one after the other. Starting the Watch tests reinstalls the iPhone app, which stops its tests partway.
