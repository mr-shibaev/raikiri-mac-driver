// Calibration: teaches the controller where a trigger or a stick rests and how far it goes. The
// controller reports raw readings while the hand moves the part, and is then told what they were.
// The pages follow ASUS Gear Link's: a menu of the four parts around the controller, a trigger
// with a dial of its press, a stick in two steps.

import GameController
import SwiftUI

struct CalibrationView: View {
    @Bindable var link: ControllerLink
    private static let names = ["Left trigger", "Right trigger", "Left stick", "Right stick"]
    private static let ways = StickSteps.ways
    /// The part in calibration, by its place in `names`; nil while the menu is shown.
    @State private var part: Int?
    /// The part of the menu the pointer is over: the picture marks it.
    @State private var pointed: Int?
    /// The last reading, and the last ten: half a second of them tells a hand that holds still.
    @State private var reading = [0, 0]
    @State private var recent: [[Int]] = []
    /// The readings of the part let go. Nil until it has held still once.
    @State private var rest: [Int]?
    /// The least and the most a stick's x and y have read since its rest was taken.
    @State private var low = [0, 0]
    @State private var high = [0, 0]
    /// How many of `ways` the stick has been pushed and held, and for how many readings in a
    /// row it has been held the way that is next, or a trigger all the way down: twenty of
    /// them, a second, make it done.
    @State private var pushed = 0
    @State private var held = 0
    /// Where on its way around the stick was last seen, and how far around it has gone, in
    /// radians. Nil while the stick is near its middle.
    @State private var angle: Double?
    @State private var turned = 0.0
    /// What was written to the controller, once the calibration is done.
    @State private var saved: String?

    private func start(_ chosen: Int) {
        stop()
        (part, pointed, reading, recent, rest) = (chosen, nil, [0, 0], [], nil)
        (pushed, held, angle, turned, saved) = (0, 0, nil, 0, nil)
        link.raw = []
        link.send(
            chosen < 2
                ? ControllerSettings.calibrateTrigger(chosen, start: true)
                : ControllerSettings.calibrateStick(chosen - 2, start: true))
    }

    /// Goes back to the menu. A part that is still in calibration is taken out of it with
    /// nothing written.
    private func stop() {
        if let part, saved == nil {
            link.send(
                part < 2
                    ? ControllerSettings.calibrateTrigger(part, start: false)
                    : ControllerSettings.calibrateStick(part - 2, start: false))
        }
        part = nil
    }

    /// Where the stick in calibration is from `middle`, as the screen has it. The right stick
    /// reads the other way round on both axes: its right and its down are the low ends, the
    /// left stick's the high ones. Seen on the controller: the dot went the wrong way.
    private func place(_ now: [Int], from middle: [Int]) -> (across: Double, down: Double) {
        let side = part == 3 ? -1.0 : 1.0
        return (Double(now[0] - middle[0]) * side, Double(now[1] - middle[1]) * side)
    }

    /// One more reading of the part in calibration.
    private func take(_ now: [Int]) {
        guard let part, saved == nil else { return }
        reading = now
        recent = (recent + [now]).suffix(10)
        // Still: ten readings in a row, half a second, within a few counts of each other.
        let still =
            recent.count == 10
            && (0...1).allSatisfy { axis in
                let values = recent.map { $0[axis] }
                return (values.max() ?? 0) - (values.min() ?? 0) < 40
            }
        let mean = (0...1).map { axis in recent.map { $0[axis] }.reduce(0, +) / recent.count }
        guard let rest else {
            // ponytail: a stick counts as let go only near the middle of its scale of twelve
            // bits, so that one held aside is not taken for its rest. A stick that rests further
            // off than that never gets past this; widen if one is ever seen.
            if still, part < 2 || mean.allSatisfy({ abs($0 - 2048) < 500 }) {
                (self.rest, low, high) = (mean, mean, mean)
            }
            return
        }
        if part >= 2 {
            roll(part - 2, now, rest: rest)
            return
        }
        // On both triggers the reading falls as the trigger goes down. Still and far above the
        // rest: the trigger was held down when its rest was taken, so this is the rest.
        if still, mean[0] > rest[0] + 1000 {
            self.rest = mean
        }
        // Far below the rest and no longer on its way: the trigger is all the way down. Held so
        // for a second it is done. The left trigger's reading keeps creeping down while it is
        // held (121, then 61 were seen), hence a step of up to 75 counts still counts as held,
        // and the lowest of the last half second is written, not their mean. The range set for
        // the trigger goes out again after it, as Gear Link sends it.
        let last = recent.dropLast().last?[0] ?? now[0]
        held = now[0] < rest[0] - 1000 && abs(now[0] - last) < 75 ? held + 1 : 0
        guard held >= 20, link.settings.triggers.indices.contains(part) else { return }
        let pressed = recent.map { $0[0] }.min() ?? now[0]
        link.write(
            [
                ControllerSettings.setTriggerTravel(rest: rest[0], pressed: pressed),
                ControllerSettings.setTrigger(part, link.settings.triggers[part]),
            ], after: [ControllerSettings.calibrateTrigger(part, start: false)])
        saved = "Saved: \(rest[0]) at rest, \(pressed) all the way down."
    }

    /// One more reading of the stick in calibration, 0 the left one or 1 the right. Apart from
    /// `take` only to keep that one within a length that still reads.
    private func roll(_ stick: Int, _ now: [Int], rest: [Int]) {
        for axis in 0...1 {
            low[axis] = min(low[axis], now[axis])
            high[axis] = max(high[axis], now[axis])
        }
        let from = place(now, from: rest)
        if pushed < 4 {
            // The first step: held far out, and more that way than aside, for a second.
            let toward = from.across * Self.ways[pushed].across + from.down * Self.ways[pushed].down
            held = toward > 800 && toward > hypot(from.across, from.down) * 0.9 ? held + 1 : 0
            if held >= 20 {
                (pushed, held) = (pushed + 1, 0)
            }
            return
        }
        // The second step counts only out at the edge, where the stick's reach is read.
        guard hypot(from.across, from.down) >= StickSteps.edge else {
            angle = nil
            return
        }
        let next = atan2(from.down, from.across)
        if let angle {
            // The shorter way from the last place to this one, either way around.
            turned += atan2(sin(next - angle), cos(next - angle))
        }
        angle = next
        guard abs(turned) >= 6 * .pi else { return }
        // The stick goes less far on one side of an axis than on the other. The shorter side
        // is its reach on both, so that every side gets to the full value.
        let reach = (0...1).map { min(high[$0] - rest[$0], rest[$0] - low[$0]) }
        link.write(
            ControllerSettings.setStickReach(center: rest, reach: reach),
            after: [ControllerSettings.calibrateStick(stick, start: false)])
        saved = "Saved: middle \(rest[0]), \(rest[1]); reach \(reach[0]) across, \(reach[1]) up and down."
    }

    var body: some View {
        Page(title: "Calibration") {
            if !link.loaded {
                Waiting(receiver: link.deviceName != nil)
            } else {
                Group {
                    if let part {
                        Card(title: Self.names[part]) { progress(part) }
                    } else {
                        menu
                    }
                }
                // Under the title, as wide as the Power pane's cards.
                .frame(maxWidth: 1040)
            }
        }
        // The readings are asked for twenty times a second while a part is in calibration; each
        // answer is taken once, so that a controller gone quiet does not pass for a still hand.
        .task(id: part) {
            while !Task.isCancelled, let part, saved == nil {
                link.send(part < 2 ? ControllerSettings.rawTrigger : ControllerSettings.rawStick)
                try? await Task.sleep(for: .milliseconds(50))
                if link.raw.count == 2 {
                    take(link.raw)
                    link.raw = []
                }
            }
        }
        // A controller that went off is out of calibration by itself.
        .onChange(of: link.loaded) {
            if !link.loaded {
                part = nil
            }
        }
        // B on the controller goes back to the menu, as in Gear Link.
        .onChange(of: LiveInput.shared.changes) {
            if part != nil, GCController.controllers().first?.extendedGamepad?.buttonB.isPressed == true {
                stop()
            }
        }
        .onDisappear { stop() }
    }
}

// The pages. Apart from the type above only to keep that one within a length that still reads.
extension CalibrationView {
    /// The four parts around the controller's picture, which marks the one the pointer is over:
    /// a trigger from the top, a stick on the front.
    private var menu: some View {
        Card(title: "What to calibrate") {
            Text(
                "Teaches the controller where a trigger or a stick rests and how far it goes: for a stick "
                    + "that drifts or does not get to its edge, and for a trigger that does not get to its "
                    + "end. What it finds takes the place of the calibration the controller had."
            )
            .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                pair(0)
                picture(marked: pointed).frame(maxWidth: 520)
                pair(2)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Two of the menu's parts, one at each side.
    private func pair(_ first: Int) -> some View {
        HStack {
            ForEach([first, first + 1], id: \.self) { index in
                Button(Self.names[index]) { start(index) }
                    .buttonStyle(PanelButton())
                    .onHover { inside in
                        pointed = inside ? index : pointed == index ? nil : pointed
                    }
                if index == first {
                    Spacer()
                }
            }
        }
        .frame(maxWidth: 760)
    }

    /// The controller with one of the four parts marked. The lights are faint, as on the
    /// Controller pane.
    private func picture(marked: Int?, mark: Color = Theme.accent) -> some View {
        ControllerPicture(
            markedStick: marked.flatMap { $0 < 2 ? nil : $0 - 2 }, markedTrigger: marked.flatMap { $0 < 2 ? $0 : nil },
            lights: [[Color]](repeating: [Theme.accent.opacity(0.3)], count: 3), mark: mark, turns: false)
    }

    /// What the hand has to do next with the part in calibration, in words and as a sign.
    private func step(_ part: Int) -> (text: String, sign: String) {
        if saved != nil {
            return ("Done.", "checkmark.circle")
        }
        if rest == nil {
            return (part < 2 ? "Let go of the trigger." : "Let go of the stick.", "hand.raised")
        }
        if part < 2 {
            return ("Press the trigger all the way down and hold it.", "arrow.down.to.line")
        }
        return pushed < 4
            ? ("Push the stick \(Self.ways[pushed].name) and hold it.", "arrow.\(Self.ways[pushed].name)")
            : ("Push the stick out to the edge and roll it clockwise three times.", "arrow.clockwise")
    }

    /// The part in calibration: what to do with it, what it reads right now, and the way back.
    @ViewBuilder private func progress(_ part: Int) -> some View {
        Label {
            Text(step(part).text)
        } icon: {
            Image(systemName: step(part).sign).foregroundStyle(saved == nil ? Color.primary : Theme.good)
        }
        .font(.title3.weight(.semibold))
        if part < 2 {
            // The dial fills up as the trigger goes down, the rest being nothing and a reading
            // of zero everything. It stands at the trigger's side of the picture; its twin on
            // the other side is not seen and only keeps the picture in the middle.
            // The last 150 counts pass for all the way down: the left trigger stops short of zero.
            let down = rest.map { Float($0[0] - reading[0]) / Float(max($0[0] - 150, 1)) } ?? 0
            // Under the dial a ring closes while the trigger is held all the way down. Done, it
            // is a check, and the trigger on the picture and the dial turn green.
            let mark = saved == nil ? Theme.accent : Theme.good
            let dial = RangeDial(range: 0...100, live: { _ in min(max(down, 0), 1) }, color: mark)
                .frame(width: 200, height: 140)
                .overlay(alignment: .bottom) {
                    ZStack {
                        Circle().trim(from: 0, to: Double(held) / 20)
                            .stroke(Theme.good, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .opacity(saved == nil ? 1 : 0)
                        Image(systemName: "checkmark").font(.title.weight(.bold)).foregroundStyle(Theme.good)
                            .opacity(saved == nil ? 0 : 1)
                    }
                    .frame(width: 36, height: 36)
                    .padding(.bottom, 30)
                }
            HStack(spacing: 24) {
                dial.opacity(part == 0 ? 1 : 0)
                picture(marked: part, mark: mark).frame(width: 520)
                dial.opacity(part == 1 ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
        } else {
            StickSteps(
                from: place(reading, from: rest ?? [2048, 2048]), resting: rest != nil, pushed: pushed, held: held,
                turned: turned, done: saved != nil)
        }
        if let saved {
            Text(saved).foregroundStyle(.secondary).textSelection(.enabled)
        }
        HStack(spacing: 12) {
            // Raw readings are not amounts: no thousands separator.
            Text(verbatim: part < 2 ? "Reading \(reading[0])" : "Reading \(reading[0]), \(reading[1])")
                .monospacedDigit()
            Spacer()
            Text("B on the controller goes back too")
            Button(saved == nil ? "Cancel" : "Back") { stop() }.buttonStyle(PanelButton()).foregroundStyle(.primary)
        }
        .foregroundStyle(.secondary)
    }
}
