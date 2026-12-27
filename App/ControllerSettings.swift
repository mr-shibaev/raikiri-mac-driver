// The controller's own settings, as it reports them on its settings channel: a vendor HID
// interface of the 2.4 GHz receiver (usage page 0xFF03, report 0xB0, 63 bytes each way).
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

struct ControllerSettings {
    static let curveNames = ["Linear", "Rapid", "Gentle", "Customize 1", "Customize 2"]
    /// In the order the controller numbers its motors.
    static let motorNames = ["Bottom left", "Bottom right", "Top left", "Top right"]

    /// Everything the overview shows, in the order to ask for it.
    static let requests: [[UInt8]] =
        [[0x12, 0x04, 0x00], [0x12, 0x01, 0x01], [0x12, 0x02, 0x00], [0x12, 0x01, 0x00], [0x12, 0x01, 0x0e]]
        + (UInt8(0x02)...0x0d).map { [0x12, 0x01, $0] }

    var battery: Int?
    /// The charging cable is in. The controller says so at a full battery too.
    var charging = false
    /// The lights blink when the battery falls to this.
    var lowBatteryAlert: Int?
    /// Where each trigger's travel starts and ends, in percent: left, then right.
    var triggers: [ClosedRange<Int>] = []
    /// Motor strengths in percent, see `motorNames`.
    var vibration: [Int] = []
    /// What the rear buttons M1...M6 act as, by button code.
    var rearButtons: [Int: UInt8] = [:]
    /// The five curve slots of each stick, by slot: left, then right.
    var curves: [[Int: StickCurve]] = [[:], [:]]
    /// The slot each stick uses: left, then right.
    var selectedCurve: [Int?] = [nil, nil]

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

    /// The name of a rear button's code, where it is known.
    static func buttonName(_ code: UInt8) -> String {
        buttons.first { $0.code == code }?.name ?? String(format: "0x%02x", code)
    }

    /// Takes one answer from the controller. Returns false for anything it does not know.
    mutating func apply(_ answer: [UInt8]) -> Bool {
        guard answer.count >= 20, answer[0] == 0x12 else { return false }
        let data = answer.dropFirst(4).map(Int.init)
        switch (answer[1], answer[2]) {
        case (0x04, 0x00):
            battery = data[0]
            lowBatteryAlert = data[2]
            charging = data[5] == 1
        case (0x01, 0x01):
            triggers = [data[0]...max(data[0], data[1]), data[2]...max(data[2], data[3])]
        case (0x02, 0x00):
            vibration = Array(data[0..<4])
        case (0x01, 0x00), (0x01, 0x0e):
            // M1...M4 come in one answer, M5 and M6 in the other: four bytes a button, its code first.
            let first = answer[2] == 0 ? 1 : 5
            for button in first...min(first + 3, 6) { rearButtons[button] = answer[4 + ((button - first) * 4)] }
        case (0x01, 0x0c), (0x01, 0x0d):
            selectedCurve[Int(answer[2]) - 0x0c] = data[0]
        case (0x01, 0x02...0x0b):
            let slot = Int(answer[2]) - 0x02
            curves[slot / 5][slot % 5] = StickCurve(
                deadZone: data[0], points: (0..<4).map { (x: data[1 + ($0 * 2)], y: data[2 + ($0 * 2)]) },
                outerThreshold: data[9], invertX: data[10] != 0, invertY: data[11] != 0)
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

    /// Rear button M1...M6 acts as the button with this code; the "Disabled" code is its own kind.
    static func setRearButton(_ button: Int, code: UInt8) -> [UInt8] {
        [0x51, 0, 0, 0, UInt8(0x0f + button), 0x02, code, code == 0xff ? 0x01 : 0x02]
    }
}
