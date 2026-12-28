// The two steps of a stick's calibration as the Calibration pane draws them, side by side, in
// the layout of ASUS Gear Link's: push and hold each way, then three turns around the edge.

import SwiftUI

struct StickSteps: View {
    /// The four ways a stick is pushed in its first step, as the screen has them.
    static let ways: [(name: String, across: Double, down: Double)] = [
        ("right", 1, 0), ("down", 0, 1), ("left", -1, 0), ("up", 0, -1),
    ]
    // ponytail: one number for both sticks, 9/10 of the 1500 a full push is drawn as, which is
    // about what both reach on their shorter sides. Measure per stick if one never gets there.
    /// How far from its rest, in raw counts, a stick is taken to be out at its edge: on the
    /// track of the second step's disc, where its turns count.
    static let edge = 1350.0
    /// Half the width of a step's disc, and how far from its middle the track's middle is.
    private static let radius = 120.0
    private static let track = 108.0

    /// Where the stick is from its rest, as the screen has it, in raw counts.
    let from: (across: Double, down: Double)
    /// False until the stick's rest is known: nothing is asked of the hand before that.
    let resting: Bool
    /// How many of `ways` are done, and how far the one that is next is held, of 20.
    let pushed: Int
    let held: Int
    /// How far around the stick has gone in the second step, in radians.
    let turned: Double
    /// True once the calibration is written.
    let done: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(alignment: .top, spacing: 80) {
            field(
                "Step 1: push and hold each way", live: pushed < 4 && !done,
                parts: Self.ways.map { "arrow.\($0.name)" }, done: pushed
            ) { pushes }
            field(
                "Step 2: push to the edge, then three turns clockwise", live: pushed == 4,
                parts: ["1", "2", "3"], done: min(3, Int(abs(turned) / (2 * .pi)))
            ) { turns }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    /// One step: its name, a disc with a track around it and `marks` on both, and under them
    /// the step's parts in a row, the first `done` of them in green. While it is the step's
    /// turn the stick is a dot on the disc; pushed all the way it is on the track.
    private func field<Marks: View>(
        _ name: String, live: Bool, parts: [String], done: Int, @ViewBuilder marks: () -> Marks
    ) -> some View {
        let far = max(Self.edge / 0.9, hypot(from.across, from.down))
        return VStack(spacing: 14) {
            Text(name).font(.body.weight(.medium)).foregroundStyle(.secondary)
            ZStack {
                Circle().fill(Theme.well)
                Circle().fill(Theme.background).padding((Self.radius - Self.track) * 2)
                marks()
                if live, !self.done {
                    Circle().fill(.white).frame(width: 16, height: 16)
                        .offset(x: from.across / far * Self.track, y: from.down / far * Self.track)
                }
            }
            .frame(width: Self.radius * 2, height: Self.radius * 2)
            HStack(spacing: 0) {
                ForEach(parts.indices, id: \.self) { index in
                    if index > 0 {
                        Rectangle().fill(index <= done ? Theme.good : Theme.raised).frame(width: 18, height: 2)
                    }
                    Image(systemName: "\(parts[index]).circle\(index < done ? ".fill" : "")")
                        .font(.title2)
                        .foregroundStyle(index < done ? Theme.good : Color.white.opacity(index == done ? 0.9 : 0.3))
                }
            }
        }
        .opacity(live ? 1 : 0.4)
    }

    /// What the first step's disc shows: the four ways as arrows on its track, a green check
    /// in place of each one done, from the middle to the one that is next a beam of chevrons
    /// that run that way (and stand still for those who asked for less motion), and around
    /// the stick's dot a ring that closes while the stick is held there.
    @ViewBuilder private var pushes: some View {
        ForEach(Self.ways.indices, id: \.self) { index in
            Image(systemName: index < pushed ? "checkmark.circle.fill" : "arrow.\(Self.ways[index].name)")
                .font(.body.weight(.bold))
                .foregroundStyle(
                    index < pushed ? Theme.good : Color.white.opacity(index == pushed && resting ? 1 : 0.3)
                )
                .offset(x: Self.ways[index].across * Self.track, y: Self.ways[index].down * Self.track)
        }
        if resting, pushed < 4, !done {
            let way = Self.ways[pushed]
            TimelineView(.animation(minimumInterval: 0.2, paused: calm)) { time in
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { index in
                        Image(systemName: "chevron.right")
                            .opacity(calm || Int(time.date.timeIntervalSinceReferenceDate * 5) % 4 == index ? 1 : 0.35)
                    }
                }
                .font(.body.weight(.heavy)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    LinearGradient(
                        colors: [Theme.accent.opacity(0), Theme.accent.opacity(0.3)], startPoint: .leading,
                        endPoint: .trailing), in: Capsule()
                )
                .rotationEffect(.radians(atan2(way.down, way.across)))
                .offset(x: way.across * Self.track / 2, y: way.down * Self.track / 2)
            }
            if held > 0 {
                Circle().trim(from: 0, to: Double(held) / 20)
                    .stroke(Theme.good, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 32, height: 32)
                    .offset(x: way.across * Self.track, y: way.down * Self.track)
            }
        }
    }

    /// What the second step's disc shows: the track in green once the stick is out on it (and
    /// when all is done), on the track the way to roll, an arrow at each of the four sides to
    /// the next one, clockwise (the other way around counts as well), and in the middle how
    /// many turns are done.
    @ViewBuilder private var turns: some View {
        if done || pushed == 4 && hypot(from.across, from.down) >= Self.edge {
            Circle().strokeBorder(Theme.good.opacity(0.55), lineWidth: (Self.radius - Self.track) * 2)
        }
        ForEach(Self.ways.indices, id: \.self) { index in
            Image(systemName: "arrow.\(Self.ways[(index + 1) % 4].name)")
                .font(.body.weight(.bold))
                .offset(x: Self.ways[index].across * Self.track, y: Self.ways[index].down * Self.track)
        }
        Text(verbatim: "\(min(3, Int(abs(turned) / (2 * .pi))))")
            .font(.system(size: 56, weight: .semibold)).monospacedDigit()
            .foregroundStyle(done ? Theme.good : Color.primary)
    }
}
