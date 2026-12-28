// Settings: the controller's own settings, changed here and saved in the controller itself.
// The tabs are those of the controller maker's settings page, so that the same thing is found
// in the same place.

import GameController
import SwiftUI

struct SettingsView: View {
    @Bindable var link: ControllerLink
    @State private var tab = 0
    /// The stick on the Stick tab: 0 is the left, 1 the right.
    @State private var stick = 0
    /// The rear button being set up on the Button Settings tab, M1...M6.
    @State private var rear = 5
    /// True while that button's list of choices is open.
    @State private var choosing = false
    /// The vibration motor whose strength was changed last on the Vibration tab.
    @State private var motor: Int?
    /// True while the reset of everything waits for a yes.
    @State private var resetting = false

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

    /// One side's settings on each side of the picture: the left hand's on the left. The
    /// columns are those of the Device Information page.
    private func around<Side: View>(_ picture: ControllerPicture, @ViewBuilder side: (Int) -> Side) -> some View {
        HStack(alignment: .top, spacing: 12) {
            side(0).frame(width: Theme.sideWidth)
            picture.frame(maxWidth: 520).frame(maxWidth: .infinity)
            side(1).frame(width: Theme.sideWidth)
        }
    }

    private var triggers: some View {
        around(ControllerPicture(rearButtons: link.settings.rearButtons)) { side in
            let send = { link.write([ControllerSettings.setTrigger(side, link.settings.triggers[side])]) }
            Card(title: side == 0 ? "Left trigger" : "Right trigger") {
                RangeDial(range: link.settings.triggers[side]) { (side == 0 ? $0.leftTrigger : $0.rightTrigger).value }
                    .frame(width: 240, height: 140)
                    .frame(maxWidth: .infinity)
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
            .overlay(alignment: .topTrailing) {
                reset(side == 0 ? "the left trigger" : "the right trigger") { link.settings.resetTrigger(side) }
            }
        }
    }

    private var sticks: some View {
        let slot = link.settings.selectedCurve[stick] ?? 0
        let send = {
            if let curve = link.settings.curves[stick][slot] {
                link.write([ControllerSettings.setCurve(stick: stick, slot: slot, curve)])
            }
        }
        return VStack(alignment: .leading, spacing: 14) {
            Tabs(names: ["Left", "Right"], selection: $stick)
            if let curve = link.settings.curves[stick][slot] {
                HStack(alignment: .top, spacing: 14) {
                    Card(title: "Response Curve") {
                        Tabs(
                            names: ControllerSettings.curveNames,
                            selection: Binding(
                                get: { slot },
                                set: {
                                    link.settings.selectedCurve[stick] = $0
                                    link.write([ControllerSettings.selectCurve(stick: stick, slot: $0)])
                                }))
                        // ponytail: the curve's points are shown, not moved. Dragging them is for the
                        // two Customize slots, once somebody needs it.
                        CurveChart(curve: curve).frame(height: 320)
                    }
                    .overlay(alignment: .topTrailing) {
                        // As in Gear Link: the chosen curve of the chosen stick, with its range.
                        reset("this curve of this stick, with its range and inverts") {
                            link.settings.resetCurve(stick: stick, slot: slot)
                        }
                    }
                    // The picture marks the stick being set up.
                    ControllerPicture(markedStick: stick, turns: false, rearButtons: link.settings.rearButtons)
                        .frame(width: 280)
                        .frame(maxHeight: .infinity)
                    Card(title: "Range", fill: true) {
                        // The stick's travel in use, from the dead zone to the outer threshold. It
                        // fills up by how far the stick is from its middle, in any direction.
                        RangeDial(range: min(curve.deadZone, curve.outerThreshold)...curve.outerThreshold) {
                            let pad = stick == 0 ? $0.leftThumbstick : $0.rightThumbstick
                            return min(1, hypot(pad.xAxis.value, pad.yAxis.value))
                        }
                        .frame(width: 240, height: 140)
                        .frame(maxWidth: .infinity)
                        // The curve has to keep rising, so both ends stop short of its points.
                        LevelSlider(
                            name: "Dead Zone",
                            value: Binding(
                                get: { curve.deadZone }, set: { link.settings.curves[stick][slot]?.deadZone = $0 }),
                            range: 0...max(0, (curve.points.first?.x ?? 1) - 1), done: send)
                        LevelSlider(
                            name: "Outer Threshold",
                            value: Binding(
                                get: { curve.outerThreshold },
                                set: { link.settings.curves[stick][slot]?.outerThreshold = $0 }),
                            range: min(100, (curve.points.last?.x ?? 99) + 1)...100, done: send)
                        ForEach(["Invert X", "Invert Y"], id: \.self) { name in
                            let axis: WritableKeyPath<StickCurve, Bool> = name == "Invert X" ? \.invertX : \.invertY
                            Button {
                                link.settings.curves[stick][slot]?[keyPath: axis].toggle()
                                send()
                            } label: {
                                Label(name, systemImage: curve[keyPath: axis] ? "checkmark.square.fill" : "square")
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(curve[keyPath: axis] ? .isSelected : [])
                        }
                    }
                    .frame(width: 320)
                }
                // As tall as the curve's card, so that the range's card can fill that height.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Some of the rear buttons with what they act as. A click marks the button on the picture
    /// and drops down the list of what it can act as.
    private func column(_ buttons: [Int]) -> some View {
        VStack(spacing: 8) {
            ForEach(buttons, id: \.self) { button in
                Button {
                    rear = button
                    choosing = true
                } label: {
                    HStack {
                        Text(ControllerSettings.rearNames[button - 1])
                        Text("M\(button)").font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Text(link.settings.rearButtons[button].map(ControllerSettings.buttonName) ?? "-")
                        Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(PanelButton(lit: rear == button))
                .popover(
                    isPresented: Binding(get: { choosing && rear == button }, set: { choosing = $0 }),
                    arrowEdge: .bottom
                ) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(120), spacing: 8), count: 2), spacing: 8) {
                        ForEach(ControllerSettings.buttons, id: \.code) { choice in
                            Button {
                                link.settings.rearButtons[button] = choice.code
                                link.write([ControllerSettings.setRearButton(button, code: choice.code)])
                                choosing = false
                            } label: {
                                Text(choice.name).frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PanelButton(lit: link.settings.rearButtons[button] == choice.code))
                            .accessibilityAddTraits(link.settings.rearButtons[button] == choice.code ? .isSelected : [])
                        }
                    }
                    .padding(12)
                    .background(Theme.background)
                    .environment(\.colorScheme, .dark)
                }
            }
        }
    }

    private var buttons: some View {
        // The picture turns to the side the chosen button is on.
        around(ControllerPicture(marked: rear, rearButtons: link.settings.rearButtons)) { side in
            let buttons = side == 0 ? [5, 2, 4] : [6, 1, 3]
            Card(title: side == 0 ? "Left buttons" : "Right buttons") {
                column(buttons)
            }
            .overlay(alignment: .topTrailing) {
                reset(side == 0 ? "the left buttons" : "the right buttons") {
                    link.settings.resetRearButtons(buttons)
                }
            }
        }
    }

    private var vibration: some View {
        // The picture shows the four motors and marks the one whose strength was changed last.
        let picture = ControllerPicture(
            motors: true, motor: motor, turns: false, rearButtons: link.settings.rearButtons)
        return around(picture) { side in
            Card(title: side == 0 ? "Left motors" : "Right motors") {
                // The motors are numbered bottom left, bottom right, top left, top right.
                ForEach([side + 2, side], id: \.self) { motor in
                    LevelSlider(
                        name: motor > 1 ? "Top" : "Bottom",
                        value: Binding(
                            get: { link.settings.vibration[motor] },
                            set: {
                                link.settings.vibration[motor] = $0
                                self.motor = motor
                            }), range: 0...100
                    ) {
                        // The motor runs at the new strength while it is being saved, to be felt.
                        let strength = link.settings.vibration[motor]
                        link.write(
                            [
                                ControllerSettings.runMotor(motor, strength: strength),
                                ControllerSettings.setVibration(motor: motor, strength: strength),
                            ], after: [ControllerSettings.runMotor(motor, strength: 0)])
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                reset(side == 0 ? "the left motors" : "the right motors") {
                    link.settings.resetMotors([side + 2, side])
                }
            }
        }
    }

    var body: some View {
        Page(title: "Settings") {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Tabs(names: ["Trigger", "Stick", "Button Settings", "Vibration"], selection: $tab)
                    Spacer()
                    // Not a tab's reset: it stands apart from the cards and says what it covers.
                    Button("Reset all settings") { resetting = true }
                        .buttonStyle(PanelButton())
                        .disabled(!link.loaded)
                        .confirmationDialog("Reset all settings?", isPresented: $resetting) {
                            Button("Reset all settings", role: .destructive) { link.write(link.settings.resetAll()) }
                        } message: {
                            Text(
                                "Both triggers, every curve of both sticks, the rear buttons and vibration of "
                                    + "this profile go back to what the controller ships with.")
                        }
                }
                if !link.loaded {
                    Text(
                        link.deviceName == nil
                            ? "Plug in the 2.4 GHz receiver: settings are changed through it"
                            : "Waiting for the controller to answer"
                    )
                    .foregroundStyle(.secondary)
                } else {
                    switch tab {
                    case 0: triggers
                    case 1: sticks
                    case 2: buttons
                    default: vibration
                    }
                }
            }
        }
    }
}
