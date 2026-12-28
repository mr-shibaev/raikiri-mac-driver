// The Controller pane: what the controller is doing right now and how it is set up, changed
// right in the cards and saved in the controller itself. The cards are laid out as on the
// controller maker's own settings page, so that the same thing is found in the same place: the
// left side's settings on the left, the right side's on the right, the rear buttons above and
// below the controller. The page fills the window's height.

import GameController
import SwiftUI

struct ControllerView: View {
    @Bindable var link: ControllerLink
    /// What the pointer is over in the cards: a rear button M1...M6, a stick or a trigger (0 left,
    /// 1 right), a motor in the controller's order. The picture marks it.
    @State private var pointed: Int?
    @State private var pointedStick: Int?
    @State private var pointedTrigger: Int?
    @State private var pointedMotor: Int?
    /// The side whose vibration card the pointer is over: the picture then shows all the motors,
    /// so that they do not come and go as the pointer moves between the card's sliders.
    @State private var pointedVibration: Int?
    /// True while the reset of everything waits for a yes.
    @State private var resetting = false

    /// Keeps `mark` at `value` while the pointer is over a view: for its `onHover`.
    private func hover(_ mark: Binding<Int?>, _ value: Int) -> (Bool) -> Void {
        { inside in
            if inside {
                mark.wrappedValue = value
            } else if mark.wrappedValue == value {
                mark.wrappedValue = nil
            }
        }
    }

    /// A card's own reset, for its top right corner: `changes` puts that card's settings back
    /// to what the controller ships with and returns what to send.
    private func reset(_ what: String, changes: @escaping () -> [[UInt8]]) -> some View {
        Button("Reset") { link.write(changes()) }
            .buttonStyle(PanelButton(small: true))
            .help("Puts \(what) back to what the controller ships with")
            .accessibilityLabel("Reset \(what)")
            // On the title's line, its right edge on the card's content edge.
            .padding(.top, 12)
            .padding(.trailing, 16)
    }

    // One side's cards: 0 is the left, 1 the right.

    private func trigger(_ side: Int) -> some View {
        let send = { link.write([ControllerSettings.setTrigger(side, link.settings.triggers[side])]) }
        return Card(title: side == 0 ? "Left trigger" : "Right trigger", fill: true) {
            HStack(spacing: 14) {
                RangeDial(range: link.settings.triggers[side]) {
                    (side == 0 ? $0.leftTrigger : $0.rightTrigger).value
                }
                .frame(width: 108, height: 76)
                VStack(spacing: 10) {
                    // ponytail: the controller's own limits are not known, so the two ends are
                    // kept well apart. Widen once the limits are known.
                    LevelSlider(
                        name: "Start",
                        value: Binding(
                            get: { link.settings.triggers[side].lowerBound },
                            set: { link.settings.triggers[side] = $0...link.settings.triggers[side].upperBound }),
                        range: 0...45, done: send)
                    LevelSlider(
                        name: "End",
                        value: Binding(
                            get: { link.settings.triggers[side].upperBound },
                            set: { link.settings.triggers[side] = link.settings.triggers[side].lowerBound...$0 }),
                        range: 55...100, done: send)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            reset(side == 0 ? "the left trigger" : "the right trigger") { link.settings.resetTrigger(side) }
        }
        .frame(width: Theme.sideWidth)
        .onHover(perform: hover($pointedTrigger, side))
    }

    /// A stick's travel in use, from the dead zone to the outer threshold, with the sliders that
    /// set its two ends. Apart from the stick's card only to keep that one within a length that
    /// still reads.
    private func travel(_ side: Int, _ slot: Int, _ curve: StickCurve, _ send: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            // The dial fills up by how far the stick is from its middle, in any direction.
            RangeDial(range: min(curve.deadZone, curve.outerThreshold)...curve.outerThreshold) {
                let pad = side == 0 ? $0.leftThumbstick : $0.rightThumbstick
                return min(1, hypot(pad.xAxis.value, pad.yAxis.value))
            }
            .frame(width: 108, height: 76)
            VStack(spacing: 10) {
                // The curve has to keep rising, so both ends stop short of its points.
                LevelSlider(
                    name: "Dead Zone",
                    value: Binding(get: { curve.deadZone }, set: { link.settings.curves[side][slot]?.deadZone = $0 }),
                    range: 0...max(0, (curve.points.first?.x ?? 1) - 1), done: send)
                LevelSlider(
                    name: "Outer Threshold",
                    value: Binding(
                        get: { curve.outerThreshold },
                        set: { link.settings.curves[side][slot]?.outerThreshold = $0 }),
                    range: min(100, (curve.points.last?.x ?? 99) + 1)...100, done: send)
            }
        }
    }

    @ViewBuilder private func stick(_ side: Int) -> some View {
        if let slot = link.settings.selectedCurve[side], let curve = link.settings.curves[side][slot] {
            let send = {
                if let curve = link.settings.curves[side][slot] {
                    link.write([ControllerSettings.setCurve(stick: side, slot: slot, curve)])
                }
            }
            Card(title: side == 0 ? "Left stick" : "Right stick", fill: true) {
                HStack(spacing: 10) {
                    Dropdown(
                        title: ControllerSettings.curveNames[slot], names: ControllerSettings.curveNames, chosen: slot
                    ) {
                        link.settings.selectedCurve[side] = $0
                        link.write([ControllerSettings.selectCurve(stick: side, slot: $0)])
                    }
                    .accessibilityLabel("Response curve: \(ControllerSettings.curveNames[slot])")
                    Text("Invert").foregroundStyle(.secondary)
                    ForEach(["X", "Y"], id: \.self) { name in
                        let axis: WritableKeyPath<StickCurve, Bool> = name == "X" ? \.invertX : \.invertY
                        Button {
                            link.settings.curves[side][slot]?[keyPath: axis].toggle()
                            send()
                        } label: {
                            Label(name, systemImage: curve[keyPath: axis] ? "checkmark.square.fill" : "square")
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Invert \(name)")
                        .accessibilityAddTraits(curve[keyPath: axis] ? .isSelected : [])
                    }
                }
                travel(side, slot, curve, send)
                // ponytail: the curve's points are shown, not moved. Dragging them is for the two
                // Customize slots, once somebody needs it.
                // The chart takes the height that is left, as far as it stays about square.
                CurveChart(curve: curve)
                    .aspectRatio(1.05, contentMode: .fit)
                    .frame(minHeight: 185, maxHeight: .infinity)
            }
            .overlay(alignment: .topTrailing) {
                // As in Gear Link: the chosen curve of this stick, with its range and inverts.
                reset("this curve of the \(side == 0 ? "left" : "right") stick, with its range and inverts") {
                    link.settings.resetCurve(stick: side, slot: slot)
                }
            }
            .frame(width: Theme.sideWidth)
            .onHover(perform: hover($pointedStick, side))
        } else {
            // Keeps the picture in the middle while a stick's curve is not read yet.
            Color.clear.frame(width: Theme.sideWidth)
        }
    }

    private func vibration(_ side: Int) -> some View {
        Card(title: side == 0 ? "Left vibration" : "Right vibration", fill: true) {
            // The motors answer in the order bottom left, bottom right, top left, top right.
            ForEach([side + 2, side], id: \.self) { motor in
                LevelSlider(
                    name: motor > 1 ? "Top" : "Bottom",
                    value: Binding(
                        get: { link.settings.vibration[motor] }, set: { link.settings.vibration[motor] = $0 }),
                    range: 0...100
                ) {
                    // The motor runs at the new strength while it is being saved, to be felt.
                    let strength = link.settings.vibration[motor]
                    link.write(
                        [
                            ControllerSettings.runMotor(motor, strength: strength),
                            ControllerSettings.setVibration(motor: motor, strength: strength),
                        ], after: [ControllerSettings.runMotor(motor, strength: 0)])
                }
                .onHover(perform: hover($pointedMotor, motor))
            }
        }
        .overlay(alignment: .topTrailing) {
            reset(side == 0 ? "the left motors" : "the right motors") {
                link.settings.resetMotors([side + 2, side])
            }
        }
        .frame(width: Theme.sideWidth)
        .onHover(perform: hover($pointedVibration, side))
    }

    /// What some of the rear buttons act as, each with the list of what it can act as. The one
    /// under the pointer is marked on the picture, which turns to the side it is on.
    private func rear(_ title: String, _ buttons: [Int]) -> some View {
        Card(title: title, fill: true) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(buttons, id: \.self) { button in
                    let code = link.settings.rearButtons[button]
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(ControllerSettings.rearNames[button - 1]) (M\(button))")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        Dropdown(
                            title: code.map(ControllerSettings.buttonName) ?? "-",
                            names: ControllerSettings.buttons.map(\.name),
                            chosen: ControllerSettings.buttons.firstIndex { $0.code == code }, columns: 2
                        ) { choice in
                            link.settings.rearButtons[button] = ControllerSettings.buttons[choice].code
                            link.write([
                                ControllerSettings.setRearButton(button, code: ControllerSettings.buttons[choice].code)
                            ])
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onHover(perform: hover($pointed, button))
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            reset("the \(title.lowercased())") { link.settings.resetRearButtons(buttons) }
        }
    }

    var body: some View {
        Page(title: "Controller") {
            // Three rows of three. The cards of the first and the last row are as tall as the
            // tallest of their row; the middle row, with the picture and the sticks' charts,
            // takes the height that is left.
            VStack(spacing: 12) {
                if link.loaded {
                    HStack(spacing: 12) {
                        trigger(0)
                        rear("Front buttons", [5, 6])
                        trigger(1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    if link.loaded {
                        stick(0)
                    }
                    ControllerPicture(
                        marked: pointed, motors: pointedVibration != nil, motor: pointedMotor,
                        markedStick: pointedStick, markedTrigger: pointedTrigger,
                        // The lights are faint here: at full strength they compete with the part
                        // the pointer marks.
                        lights: [[Color]](repeating: [Theme.accent.opacity(0.3)], count: 3),
                        rearButtons: link.settings.rearButtons
                    )
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if link.loaded {
                        stick(1)
                    }
                }
                if link.loaded {
                    HStack(spacing: 12) {
                        vibration(0)
                        rear("Back paddles", [2, 4, 1, 3])
                        vibration(1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(
                        link.deviceName == nil
                            ? "Plug in the 2.4 GHz receiver: settings are read and changed through it"
                            : "Waiting for the controller to answer"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }
            .overlay(alignment: .topTrailing) {
                // Not a card's reset: it stands apart from the cards, on the title's line, and
                // says what it covers.
                Button("Reset all settings") { resetting = true }
                    .buttonStyle(PanelButton())
                    .disabled(!link.loaded)
                    .confirmationDialog("Reset all settings?", isPresented: $resetting) {
                        Button("Reset all settings", role: .destructive) { link.write(link.settings.resetAll()) }
                    } message: {
                        Text(
                            "Both triggers, every curve of both sticks, the rear buttons and vibration of "
                                + "this profile go back to what the controller ships with. The lights stay.")
                    }
                    .alignmentGuide(.top) { $0[.bottom] + 16 }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            link.refresh()
        }
    }
}
