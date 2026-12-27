// Checks App/ControllerSettings.swift against answers captured from a real controller.
// Built together with that file by `make test`; a failed check stops the run.

/// A captured answer: its meaningful bytes, padded with zeros to the report's 63 bytes.
func answer(_ bytes: UInt8...) -> [UInt8] {
    bytes + [UInt8](repeating: 0, count: 63 - bytes.count)
}

@main
enum SettingsTest {
    static func main() {
        var settings = ControllerSettings()

        precondition(settings.apply(answer(0x12, 0x04, 0x00, 0x00, 0x58, 0x03, 0x14, 0x36, 0x10)))
        precondition(settings.battery == 88 && settings.lowBatteryAlert == 20)
        // Captured with the charging cable in, then a moment after it was pulled out.
        precondition(settings.apply(answer(0x12, 0x04, 0x00, 0x00, 0x63, 0x03, 0x14, 0x50, 0x10, 0x01)))
        precondition(settings.battery == 99 && settings.charging)
        precondition(settings.apply(answer(0x12, 0x04, 0x00, 0x00, 0x63, 0x03, 0x14, 0x50, 0x10, 0x00)))
        precondition(!settings.charging)

        precondition(settings.apply(answer(0x12, 0x01, 0x01, 0x00, 0x0a, 0x5a, 0x0a, 0x5a)))
        precondition(settings.triggers == [10...90, 10...90])

        // Captured while the top left motor was set to 70.
        precondition(settings.apply(answer(0x12, 0x02, 0x00, 0x00, 0x50, 0x50, 0x46, 0x50)))
        precondition(settings.vibration == [80, 80, 70, 80])
        precondition(ControllerSettings.motorNames[2] == "Top left")

        precondition(
            settings.apply(
                answer(
                    0x12, 0x01, 0x00, 0x00, 0x07, 0x02, 0x00, 0x00, 0x06, 0x02, 0x00, 0x00, 0x1b, 0x02, 0x00, 0x00,
                    0x1a, 0x02)))
        precondition(settings.apply(answer(0x12, 0x01, 0x0e, 0x00, 0x04, 0x02, 0x00, 0x00, 0x05, 0x02)))
        let names = (1...6).map { ControllerSettings.buttonName(settings.rearButtons[$0] ?? 0) }
        precondition(names == ["RB", "LB", "RT", "LT", "LSB", "RSB"])
        precondition(ControllerSettings.buttonName(0x33) == "0x33")

        // The left stick on Rapid, the right one on Linear.
        precondition(settings.apply(answer(0x12, 0x01, 0x0c, 0x00, 0x01)))
        precondition(settings.apply(answer(0x12, 0x01, 0x0d)))
        precondition(settings.selectedCurve == [1, 0])

        // Left stick, slot 0 (Linear).
        precondition(
            settings.apply(
                answer(0x12, 0x01, 0x02, 0x00, 0x0a, 0x14, 0x14, 0x28, 0x28, 0x3c, 0x3c, 0x50, 0x50, 0x64)))
        let linear = StickCurve(deadZone: 10, points: [(20, 20), (40, 40), (60, 60), (80, 80)], outerThreshold: 100)
        precondition(settings.curves[0][0] == linear)
        // Right stick, slot 1 (Rapid), with the X axis inverted: what the controller holds after
        // "51 02 01 00 01 0a 0f 28 1e 46 32 55 4b 5f 64 01".
        precondition(
            settings.apply(
                answer(0x12, 0x01, 0x08, 0x00, 0x0a, 0x0f, 0x28, 0x1e, 0x46, 0x32, 0x55, 0x4b, 0x5f, 0x64, 0x01)))
        let rapid = StickCurve(
            deadZone: 10, points: [(15, 40), (30, 70), (50, 85), (75, 95)], outerThreshold: 100, invertX: true)
        precondition(settings.curves[1][1] == rapid)
        precondition(settings.curves[0][1] == nil)

        // Not answers to a read, or not known.
        precondition(!settings.apply(answer(0x51, 0x06, 0x00, 0x00, 0x01)))
        precondition(!settings.apply(answer(0x12, 0x03, 0x03, 0x00, 0x00, 0x32, 0x6b, 0x00, 0x6b)))
        precondition(!settings.apply([0x12, 0x04]))

        precondition(ControllerSettings.requests.count == 17)
        precondition(ControllerSettings.requests.allSatisfy { $0.count == 3 && $0[0] == 0x12 })
        writes()
        print("settings_test: ok")
    }

    /// The commands that change settings, as Gear Link was seen to send them.
    static func writes() {
        precondition(ControllerSettings.setTrigger(0, 15...90) == [0x51, 0x01, 0x00, 0x00, 0x0f, 0x5a])
        precondition(ControllerSettings.setTrigger(1, 10...90) == [0x51, 0x01, 0x01, 0x00, 0x0a, 0x5a])
        let inverted = StickCurve(
            deadZone: 10, points: [(20, 20), (40, 40), (60, 60), (80, 80)], outerThreshold: 100, invertY: true)
        let rapid = StickCurve(
            deadZone: 10, points: [(15, 40), (30, 70), (50, 85), (75, 95)], outerThreshold: 100, invertX: true)
        let leftLinear: [UInt8] = [0x51, 0x02, 0x00, 0x00, 0x00, 0x0a, 0x14, 0x14, 0x28, 0x28, 0x3c, 0x3c, 0x50, 0x50]
        precondition(ControllerSettings.setCurve(stick: 0, slot: 0, inverted) == leftLinear + [0x64, 0x00, 0x01])
        let rightRapid: [UInt8] = [0x51, 0x02, 0x01, 0x00, 0x01, 0x0a, 0x0f, 0x28, 0x1e, 0x46, 0x32, 0x55, 0x4b, 0x5f]
        precondition(ControllerSettings.setCurve(stick: 1, slot: 1, rapid) == rightRapid + [0x64, 0x01, 0x00])
        precondition(ControllerSettings.selectCurve(stick: 0, slot: 1) == [0x51, 0x06, 0x00, 0x00, 0x01])
        precondition(ControllerSettings.setVibration(motor: 2, strength: 70) == [0x51, 0x03, 0x02, 0x00, 0x46])
        precondition(ControllerSettings.runMotor(2, strength: 0) == [0x51, 0x09, 0x02, 0x00, 0x00])
        let rear: [UInt8] = [0x51, 0x00, 0x00, 0x00]
        precondition(ControllerSettings.setRearButton(1, code: 0x0b) == rear + [0x10, 0x02, 0x0b, 0x02])
        precondition(ControllerSettings.setRearButton(5, code: 0x0b) == rear + [0x14, 0x02, 0x0b, 0x02])
        precondition(ControllerSettings.setRearButton(1, code: 0xff) == rear + [0x10, 0x02, 0xff, 0x01])
        precondition(ControllerSettings.buttonName(0xff) == "Disabled" && ControllerSettings.buttonName(0x0b) == "Y")
    }
}
