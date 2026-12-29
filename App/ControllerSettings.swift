// The controller's own settings, as it reports them on its settings channel: a vendor HID
// interface of the 2.4 GHz receiver and of the controller on a cable (usage page 0xFF03, report
// 0xB0, 63 bytes each way).
// The format was worked out by watching what ASUS Gear Link sends; ASUS does not document it.
//
// A request is 0x12, a group and an item. The answer repeats those three bytes, then a zero,
// then the data. Pure parsing only: Tests/settings_test.swift covers it without a controller.

import Foundation

/// One response curve of a stick: movement in, response out, both in percent.
struct StickCurve: Equatable {
    var deadZone = 0
    /// Four points between the dead zone and the outer threshold.
    var points: [(x: Int, y: Int)] = []
    var outerThreshold = 0
    var invertX = false
    var invertY = false

    static func == (lhs: StickCurve, rhs: StickCurve) -> Bool {
        lhs.deadZone == rhs.deadZone && lhs.outerThreshold == rhs.outerThreshold
            && lhs.invertX == rhs.invertX && lhs.invertY == rhs.invertY
            && lhs.points.elementsEqual(rhs.points) { $0 == $1 }
    }
}

/// How one of the controller's lights glows.
struct Light: Equatable {
    /// See `ControllerSettings.effects`; 0xf0 is switched off.
    var effect = 0
    /// In percent. Gear Link offers 0, 25, 50, 75 and 100.
    var brightness = 50
    var red = 255
    var green = 255
    var blue = 255
    /// The other way round, for the effects that run along the light.
    var reversed = false
    /// A new color every time instead of the one above, for the comet.
    var random = false
    /// See `ControllerSettings.speeds`.
    var speed = 0x2d
}

struct ControllerSettings {
    static let curveNames = ["Linear", "Rapid", "Gentle", "Customize 1", "Customize 2"]
    /// The lights, by zone 1...3: a strip along each grip and the maker's logo on the face.
    static let zoneNames = ["Left", "Right", "Logo"]
    /// The first four are what Gear Link offers for a single zone, all seven for all at once.
    static let effects: [(code: Int, name: String)] = [
        (0, "Static"), (1, "Breathing"), (2, "Color cycle"), (4, "Reactive"), (3, "Rainbow"), (5, "Comet"),
        (6, "Battery mode"),
    ]
    static let speeds: [(code: Int, name: String)] = [(0x5a, "Slow"), (0x2d, "Normal"), (0x1e, "Fast")]
    /// In the order the controller numbers its motors.
    static let motorNames = ["Bottom left", "Bottom right", "Top left", "Top right"]

    /// Everything the app shows, in the order to ask for it.
    static let requests: [[UInt8]] =
        [
            [0x12, 0x04, 0x00], [0x12, 0x00, 0x00], [0x12, 0x01, 0x01], [0x12, 0x02, 0x00], [0x12, 0x01, 0x00],
            [0x12, 0x01, 0x0e],
        ] + (UInt8(0x02)...0x0d).map { [0x12, 0x01, $0] } + (UInt8(0x00)...0x03).map { [0x12, 0x03, $0] }

    /// The controller keeps five sets of the settings below and uses one of them: 0...4.
    static let profileNames = ["Profile 1", "Profile 2", "Profile 3", "Profile 4", "Profile 5"]
    var profile: Int?
    /// The controller's firmware, as Gear Link writes it: 3.26.03.22. Empty until it is read.
    var firmware = ""
    var battery: Int?
    /// The charging cable is in. The controller says so at a full battery too.
    var charging = false
    /// An idle controller goes to sleep after this long, by code: see `sleepTimes`. Like the
    /// alert below it is the controller's own, the same in every profile.
    var sleep: Int?
    /// The lights blink when the battery falls to this.
    var lowBatteryAlert: Int?
    /// Where each trigger's travel starts and ends, in percent: left, then right.
    var triggers: [ClosedRange<Int>] = []
    /// Motor strengths in percent, see `motorNames`.
    var vibration: [Int] = []
    /// What the rear buttons M1...M6 act as, by button code.
    var rearButtons: [Int: UInt8] = [:]
    /// For the rear buttons set to `sensitivityCode`: the stick, 0 left or 1 right, and the curve
    /// slot of it that the button changes that stick to.
    var rearCurves: [Int: (stick: Int, slot: Int)] = [:]
    /// The five curve slots of each stick, by slot: left, then right.
    var curves: [[Int: StickCurve]] = [[:], [:]]
    /// The slot each stick uses: left, then right.
    var selectedCurve: [Int?] = [nil, nil]
    /// The lights by zone, see `zoneNames`.
    var lights: [Int: Light] = [:]
    /// The zone that was set last: 0 when all three were set at once, as one.
    var lightZone: Int?

    /// Where the extra buttons M1...M6 are, as the hands holding the controller find them: four
    /// paddles on the back and two small buttons on the front, above View and Menu.
    static let rearNames = [
        "Back right, upper", "Back left, upper", "Back right, lower", "Back left, lower", "Front left", "Front right",
    ]

    /// What a rear button can act as, by code, in the order to offer them. The last one switches
    /// the button off.
    static let buttons: [(code: UInt8, name: String)] = [
        (0x08, "A"), (0x09, "B"), (0x0a, "X"), (0x0b, "Y"), (0x06, "LB"), (0x07, "RB"), (0x1a, "LT"), (0x1b, "RT"),
        (0x04, "LSB"), (0x05, "RSB"), (0x00, "D-pad up"), (0x01, "D-pad down"), (0x02, "D-pad left"),
        (0x03, "D-pad right"), (0x0e, "View"), (0x0d, "Menu"), (0xff, "Disabled"),
    ]

    /// The code of a rear button that changes a stick's response curve instead of acting as a
    /// button: Gear Link's "joystick sensitivity". The curve lasts while the button is held:
    /// tried by hand, not measured by a program.
    static let sensitivityCode: UInt8 = 0x0c

    /// The name of a rear button's code, where it is known.
    static func buttonName(_ code: UInt8) -> String {
        buttons.first { $0.code == code }?.name ?? String(format: "0x%02x", code)
    }

    /// Takes one answer from the controller. Returns false for anything it does not know.
    /// `wired` says that the answer came over the cable, not through the receiver.
    mutating func apply(_ answer: [UInt8], wired: Bool = false) -> Bool {
        guard answer.count >= 20, answer[0] == 0x12 else { return false }
        let data = answer.dropFirst(4).map(Int.init)
        switch (answer[1], answer[2]) {
        case (0x00, 0x00):
            // The firmware's version is four bytes, the last number first, each read as hex:
            // 22 03 26 03 is the 3.26.03.22 that Gear Link's Firmware Update page shows. Through
            // the receiver it comes after the profile, and the answer begins with another
            // version, 00 09 00 03, most likely the receiver's own. On the cable the
            // controller's version is what the answer begins with, and what comes after the
            // profile there (00 22 03 00) is not known. The rest is not decoded.
            profile = data[6]
            let at = wired ? 0 : 7
            firmware = String(format: "%x.%02x.%02x.%02x", data[at + 3], data[at + 2], data[at + 1], data[at])
        case (0x04, 0x00):
            battery = data[0]
            sleep = data[1]
            lowBatteryAlert = data[2]
            charging = data[5] == 1
        case (0x01, 0x01):
            triggers = [data[0]...max(data[0], data[1]), data[2]...max(data[2], data[3])]
        case (0x02, 0x00):
            vibration = Array(data[0..<4])
        case (0x01, 0x00), (0x01, 0x0e):
            // M1...M4 come in one answer, M5 and M6 in the other: four bytes a button, its code
            // first, then its kind and, for a button that changes a stick's curve, the stick and
            // the curve slot. A profile nobody has changed has each back paddle as its own code,
            // 0x10 for M1 and so on. The controller sends nothing for those and Gear Link shows
            // them as disabled.
            let first = answer[2] == 0 ? 1 : 5
            for button in first...min(first + 3, 6) {
                let record = data[((button - first) * 4)...].prefix(4)
                let code = UInt8(record[record.startIndex])
                rearButtons[button] = code == 0x0f + button ? 0xff : code
                let (stick, slot) = (record[record.startIndex + 2], record[record.startIndex + 3])
                rearCurves[button] = code == Self.sensitivityCode && stick < 2 && slot < 5 ? (stick, slot) : nil
            }
        case (0x01, 0x0c), (0x01, 0x0d):
            selectedCurve[Int(answer[2]) - 0x0c] = data[0]
        case (0x01, 0x02...0x0b):
            let slot = Int(answer[2]) - 0x02
            curves[slot / 5][slot % 5] = StickCurve(
                deadZone: data[0], points: (0..<4).map { (x: data[1 + ($0 * 2)], y: data[2 + ($0 * 2)]) },
                outerThreshold: data[9], invertX: data[10] != 0, invertY: data[11] != 0)
        case (0x03, 0x00):
            lightZone = data[0]
        case (0x03, 0x01...0x03):
            lights[Int(answer[2])] = Light(
                effect: data[0], brightness: data[1], red: data[2], green: data[3], blue: data[4],
                reversed: data[5] != 0, random: data[6] != 0, speed: data[7])
        default:
            return false
        }
        return true
    }
}

/// Changes, as the commands that make them: 0x51, what to change, which one, a zero, the new
/// value. A change lives until the controller is switched off unless `save` follows it.
extension ControllerSettings {
    static let save: [UInt8] = [0x52, 0x01]

    /// Has the controller use another profile, see `profileNames`. Gear Link sends no save after it.
    static func selectProfile(_ profile: Int) -> [UInt8] {
        [0x52, 0x00, UInt8(profile)]
    }

    /// Trigger 0 is the left one, 1 the right.
    static func setTrigger(_ trigger: Int, _ range: ClosedRange<Int>) -> [UInt8] {
        [0x51, 0x01, UInt8(trigger), 0, UInt8(range.lowerBound), UInt8(range.upperBound)]
    }

    /// Slot 0...4 of stick 0 (left) or 1 (right).
    static func setCurve(stick: Int, slot: Int, _ curve: StickCurve) -> [UInt8] {
        [0x51, 0x02, UInt8(stick), 0, UInt8(slot), UInt8(curve.deadZone)]
            + curve.points.flatMap { [UInt8($0.x), UInt8($0.y)] }
            + [UInt8(curve.outerThreshold), curve.invertX ? 1 : 0, curve.invertY ? 1 : 0]
    }

    static func selectCurve(stick: Int, slot: Int) -> [UInt8] {
        [0x51, 0x06, UInt8(stick), 0, UInt8(slot)]
    }

    /// Motors are numbered as in `motorNames`.
    static func setVibration(motor: Int, strength: Int) -> [UInt8] {
        [0x51, 0x03, UInt8(motor), 0, UInt8(strength)]
    }

    /// Runs one motor at a strength right now, until it is told strength 0.
    static func runMotor(_ motor: Int, strength: Int) -> [UInt8] {
        [0x51, 0x09, UInt8(motor), 0, UInt8(strength)]
    }

    /// Zone 1...3, or 0 for all three at once.
    static func setLight(zone: Int, _ light: Light) -> [UInt8] {
        [0x51, 0x04, UInt8(zone), 0, UInt8(light.effect), UInt8(light.brightness)]
            + [UInt8(light.red), UInt8(light.green), UInt8(light.blue)]
            + [light.reversed ? 1 : 0, light.random ? 1 : 0, UInt8(light.speed)]
    }

    /// The choices Gear Link offers for the sleep time, by code, and for the low-battery alert,
    /// in percent: 0 is never.
    static let sleepTimes: [(code: Int, name: String)] = [
        (0, "1 min"), (1, "2 min"), (2, "3 min"), (3, "5 min"), (4, "10 min"), (0xff, "Never"),
    ]
    static let alerts = [0, 10, 20, 30, 40, 50]

    /// The sleep time and the low-battery alert go out together.
    static func setPower(sleep: Int, alert: Int) -> [UInt8] {
        [0x51, 0x05, 0, 0, UInt8(sleep), UInt8(alert)]
    }

    // Calibration, in the commands Gear Link's Calibration page was seen to send. A part is put
    // into calibration, asked for its raw readings while the hand moves it, told what was
    // found, and taken out of calibration again.

    /// Trigger 0 is the left one, 1 the right.
    static func calibrateTrigger(_ trigger: Int, start: Bool) -> [UInt8] {
        [0x51, 0x0b, start ? 0x01 : 0x02, 0, UInt8(trigger)]
    }

    /// The ask for the raw reading of the trigger in calibration; the answer starts the same.
    static let rawTrigger: [UInt8] = [0x51, 0x0b, 0x03]

    /// The raw readings of the trigger in calibration when it is let go and when it is all the
    /// way down.
    static func setTriggerTravel(rest: Int, pressed: Int) -> [UInt8] {
        [0x51, 0x0b, 0x04, 0] + word(rest) + word(pressed)
    }

    /// Stick 0 is the left one, 1 the right.
    static func calibrateStick(_ stick: Int, start: Bool) -> [UInt8] {
        [0x51, 0x0a, start ? 0x00 : 0x01, 0, UInt8(stick)]
    }

    /// The ask for the raw x and y of the stick in calibration; the answer starts the same.
    static let rawStick: [UInt8] = [0x51, 0x0a, 0x02]

    /// Where the stick in calibration rests and how far it goes from there along x and y, in
    /// raw readings: first the four ends (the high ones of x and y, then the low ones), then the
    /// middle. The high ends are right and down on the left stick, left and up on the right
    /// one. Gear Link sends the ends as far from the middle on both sides of an
    /// axis, and so does this.
    static func setStickReach(center: [Int], reach: [Int]) -> [[UInt8]] {
        [
            [0x51, 0x0a, 0x03, 0] + word(center[0] + reach[0]) + word(center[1] + reach[1])
                + word(center[0] - reach[0]) + word(center[1] - reach[1]),
            [0x51, 0x0a, 0x04, 0] + word(center[0]) + word(center[1]),
        ]
    }

    /// A raw reading as the controller takes it: two bytes, the low one first.
    private static func word(_ value: Int) -> [UInt8] {
        [UInt8(value & 0xff), UInt8(value >> 8 & 0xff)]
    }

    /// Rear button M1...M6 acts as the button with this code; the "Disabled" code is its own kind.
    /// With `sensitivityCode` it changes a stick, 0 left or 1 right, to one of its curve slots.
    static func setRearButton(_ button: Int, code: UInt8, stick: Int = 0, slot: Int = 0) -> [UInt8] {
        [0x51, 0, 0, 0, UInt8(0x0f + button), 0x02, code, code == 0xff ? 0x01 : 0x02]
            + (code == sensitivityCode ? [UInt8(stick), UInt8(slot)] : [])
    }
}

/// Resets. The controller has no command for one: Gear Link's Reset buttons write the values
/// below, and so do these. Each puts a part of the settings back to those values here and
/// returns the changes that do the same in the controller.
extension ControllerSettings {
    /// The curves Gear Link's Reset writes, by slot. Captured for the left stick; the right one
    /// is taken to be the same.
    static let factoryCurves: [StickCurve] = [
        [(24, 20), (43, 40), (62, 60), (81, 80)], [(19, 40), (34, 70), (52, 85), (76, 95)],
        [(29, 5), (52, 15), (72, 30), (86, 60)], [(24, 20), (43, 40), (62, 60), (81, 80)],
        [(24, 20), (43, 40), (62, 60), (81, 80)],
    ].map { StickCurve(deadZone: 5, points: $0, outerThreshold: 100) }

    /// The look Gear Link's Lighting Reset writes to all three lights, by profile: each profile
    /// ships with its own. Rainbow, red, breathing magenta, color cycle, reactive green.
    static let factoryLights = [
        Light(effect: 3), Light(effect: 0, green: 0, blue: 0), Light(effect: 1, green: 0),
        Light(effect: 2, red: 0, green: 0), Light(effect: 4, red: 0, blue: 0),
    ]
    /// What Gear Link's Power Reset writes: sleep after 3 minutes, alert at 20%.
    static let factorySleep = 2
    static let factoryAlert = 20

    mutating func resetTrigger(_ trigger: Int) -> [[UInt8]] {
        triggers[trigger] = 10...90
        return [Self.setTrigger(trigger, 10...90)]
    }

    mutating func resetCurve(stick: Int, slot: Int) -> [[UInt8]] {
        curves[stick][slot] = Self.factoryCurves[slot]
        return [Self.setCurve(stick: stick, slot: slot, Self.factoryCurves[slot])]
    }

    /// The four paddles on the back do nothing, the two front buttons press the sticks.
    mutating func resetRearButtons(_ buttons: [Int]) -> [[UInt8]] {
        buttons.map { button in
            let code: UInt8 = button == 5 ? 0x04 : button == 6 ? 0x05 : 0xff
            rearButtons[button] = code
            rearCurves[button] = nil
            return Self.setRearButton(button, code: code)
        }
    }

    mutating func resetMotors(_ motors: [Int]) -> [[UInt8]] {
        motors.map { motor in
            vibration[motor] = 80
            return Self.setVibration(motor: motor, strength: 80)
        }
    }

    /// Everything above, with both sticks back on their first curve. Gear Link has no such
    /// reset and never resets which curve is chosen: the first one is this app's choice.
    mutating func resetAll() -> [[UInt8]] {
        var changes = resetTrigger(0) + resetTrigger(1) + resetRearButtons(Array(1...6)) + resetMotors(Array(0..<4))
        for stick in 0...1 {
            for slot in 0..<5 { changes += resetCurve(stick: stick, slot: slot) }
            selectedCurve[stick] = 0
            changes.append(Self.selectCurve(stick: stick, slot: 0))
        }
        return changes
    }
}
