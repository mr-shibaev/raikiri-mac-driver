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
        precondition(!settings.apply(answer(0x12, 0x05, 0x00)))
        precondition(!settings.apply([0x12, 0x04]))

        precondition(ControllerSettings.requests.count == 22)
        precondition(ControllerSettings.requests.allSatisfy { $0.count == 3 && $0[0] == 0x12 })
        writes()
        resets(settings)
        profiles()
        lights()
        print("settings_test: ok")
    }

    /// Captured on Gear Link's Lighting page.
    static func lights() {
        var settings = ControllerSettings()
        // The logo: static, half bright, a purple. Then the left strip as Gear Link's switch
        // leaves it when it turns the lights off.
        precondition(settings.apply(answer(0x12, 0x03, 0x03, 0x00, 0x00, 0x32, 0x6b, 0x00, 0x6b)))
        precondition(settings.lights[3] == Light(effect: 0, brightness: 50, red: 0x6b, green: 0, blue: 0x6b, speed: 0))
        precondition(settings.apply(answer(0x12, 0x03, 0x01, 0x00, 0xf0, 0, 0, 0, 0, 0, 0, 0x5a)))
        precondition(settings.lights[1]?.effect == 0xf0 && settings.lights[1]?.brightness == 0)
        // The zone that was set last was the logo, so the zones are set one by one.
        precondition(settings.apply(answer(0x12, 0x03, 0x00, 0x00, 0x03)))
        precondition(settings.lightZone == 3)
        // A rainbow on all zones, slow and the other way round; a comet of random colors on the logo.
        let rainbow = Light(effect: 3, brightness: 50, red: 0, green: 255, blue: 0, reversed: true, speed: 0x5a)
        precondition(
            ControllerSettings.setLight(zone: 0, rainbow) == [0x51, 0x04, 0, 0, 0x03, 0x32, 0, 0xff, 0, 0x01, 0, 0x5a])
        let comet = Light(effect: 5, brightness: 75, red: 255, green: 128, blue: 0, random: true)
        precondition(
            ControllerSettings.setLight(zone: 3, comet) == [0x51, 0x04, 3, 0, 0x05, 0x4b, 0xff, 0x80, 0, 0, 0x01, 0x2d])
    }

    /// Captured on Gear Link's Profile 1, then on its Profile 2, which nobody had changed.
    static func profiles() {
        var settings = ControllerSettings()
        precondition(
            settings.apply(answer(0x12, 0x00, 0x00, 0x00, 0x00, 0x09, 0x00, 0x03, 0x05, 0x07, 0x00, 0x22, 0x03, 0x26)))
        precondition(settings.profile == 0)
        precondition(
            settings.apply(answer(0x12, 0x00, 0x00, 0x00, 0x00, 0x09, 0x00, 0x03, 0x05, 0x07, 0x01, 0x22, 0x03, 0x26)))
        precondition(settings.profile == 1)
        // The controller's firmware, 3.26.03.22: after the profile through the receiver, at the
        // answer's start over the cable (captured there 2026-12-29).
        let receiver = answer(0x12, 0x00, 0x00, 0x00, 0x00, 0x09, 0x00, 0x03, 0x05, 0x07, 0x00, 0x22, 0x03, 0x26, 0x03)
        precondition(settings.apply(receiver) && settings.firmware == "3.26.03.22")
        let cable = answer(0x12, 0x00, 0x00, 0x00, 0x22, 0x03, 0x26, 0x03, 0x05, 0x07, 0x00, 0x00, 0x22, 0x03)
        precondition(settings.apply(cable, wired: true) && settings.firmware == "3.26.03.22")
        precondition(ControllerSettings.selectProfile(1) == [0x52, 0x00, 0x01])
        precondition(
            settings.apply(
                answer(
                    0x12, 0x01, 0x00, 0x00, 0x10, 0x02, 0x00, 0x00, 0x11, 0x02, 0x00, 0x00, 0x12, 0x02, 0x00, 0x00,
                    0x13, 0x02)))
        precondition((1...4).allSatisfy { settings.rearButtons[$0] == 0xff })
        // The same code on another paddle is not that paddle's own.
        precondition(
            settings.apply(answer(0x12, 0x01, 0x00, 0x00, 0x11, 0x02, 0x00, 0x00, 0x11, 0x02, 0x00, 0x00, 0x12, 0x02)))
        precondition(settings.rearButtons[1] == 0x11 && settings.rearButtons[2] == 0xff)
        // Captured 2026-12-29 over the cable, after Gear Link set M1 to "Right joystick
        // sensitivity", Rapid: the code, its kind, the stick, the curve slot.
        precondition(
            settings.apply(
                answer(
                    0x12, 0x01, 0x00, 0x00, 0x0c, 0x02, 0x01, 0x01, 0xff, 0x01, 0x00, 0x00, 0xff, 0x01, 0x00, 0x00,
                    0xff, 0x01)))
        precondition(settings.rearButtons[1] == ControllerSettings.sensitivityCode && settings.rearButtons[2] == 0xff)
        precondition(settings.rearCurves[1].map { $0 == (1, 1) } == true && settings.rearCurves[2] == nil)
        // What Gear Link wrote for that, and for the left stick's Customize 2.
        let rear: [UInt8] = [0x51, 0x00, 0x00, 0x00, 0x10, 0x02, 0x0c, 0x02]
        precondition(ControllerSettings.setRearButton(1, code: 0x0c, stick: 1, slot: 1) == rear + [0x01, 0x01])
        precondition(ControllerSettings.setRearButton(1, code: 0x0c, stick: 0, slot: 4) == rear + [0x00, 0x04])
        // A stick or a slot that does not exist is not taken for a curve.
        precondition(settings.apply(answer(0x12, 0x01, 0x00, 0x00, 0x0c, 0x02, 0x02, 0x09)))
        precondition(settings.rearCurves[1] == nil)
        // A reset forgets the curve.
        precondition(settings.apply(answer(0x12, 0x01, 0x00, 0x00, 0x0c, 0x02, 0x00, 0x02)))
        _ = settings.resetRearButtons([1])
        precondition(settings.rearButtons[1] == 0xff && settings.rearCurves[1] == nil)
    }

    /// The resets, as Gear Link's Reset buttons were seen to write them.
    static func resets(_ loaded: ControllerSettings) {
        var settings = loaded
        precondition(settings.resetTrigger(1) == [[0x51, 0x01, 0x01, 0x00, 0x0a, 0x5a]])
        let rapid: [UInt8] = [0x51, 0x02, 0x00, 0x00, 0x01, 0x05, 0x13, 0x28, 0x22, 0x46, 0x34, 0x55, 0x4c, 0x5f]
        precondition(settings.resetCurve(stick: 0, slot: 1) == [rapid + [0x64, 0x00, 0x00]])
        let gentle: [UInt8] = [0x51, 0x02, 0x00, 0x00, 0x02, 0x05, 0x1d, 0x05, 0x34, 0x0f, 0x48, 0x1e, 0x56, 0x3c]
        precondition(settings.resetCurve(stick: 0, slot: 2) == [gentle + [0x64, 0x00, 0x00]])
        precondition(settings.curves[0][1]?.deadZone == 5 && settings.curves[0][2]?.points.last?.x == 86)
        precondition(settings.resetRearButtons([1]) == [[0x51, 0x00, 0x00, 0x00, 0x10, 0x02, 0xff, 0x01]])
        precondition(settings.resetMotors([2]) == [[0x51, 0x03, 0x02, 0x00, 0x50]])
        precondition(settings.vibration == [80, 80, 80, 80])
        // Two triggers, six buttons, four motors, and five curves and a choice for each stick.
        precondition(settings.resetAll().count == 24)
        precondition(
            settings.selectedCurve == [0, 0] && settings.rearButtons[5] == 0x04 && settings.rearButtons[2] == 0xff)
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
