// raikiri-probe: shows the gamepad the driver publishes, both as raw HID reports and as the
// GameController framework sees it. It sends nothing to the controller unless asked to rumble.
//
//   raikiri-probe [--seconds N] [--rumble] [--times]
//
// --rumble plays one second of full-strength rumble through GameController on every press of A.
// --times adds to every button line when it happened, in ms of wall-clock time (for HID, when
// the USB transfer ended), to compare with the time another program saw the same press.
//
// Each press prints one "HID" line and one "GC" line with the same name, so a missing or
// mismatched line shows where a button gets lost. On exit (after N seconds or Ctrl-C) it prints
// the range every stick and trigger covered, how long events took to arrive from USB and how
// often they came.

import CoreHaptics
import Foundation
import GameController
import IOKit.hid

setvbuf(stdout, nil, _IOLBF, 0)

/// One moment of controller state: named on/off facts and named analog values.
struct Snapshot {
    var pressed: [String: Bool] = [:]
    var axes: [String: Double] = [:]

    /// Sticks as -1...1 with up and right positive, triggers as 0...1.
    mutating func setAnalog(lx: Double, ly: Double, rx: Double, ry: Double, lt: Double, rt: Double) {
        axes = ["LX": lx, "LY": ly, "RX": rx, "RY": ry, "LT": lt, "RT": rt]
        pressed["LS left"] = lx < -0.5
        pressed["LS right"] = lx > 0.5
        pressed["LS up"] = ly > 0.5
        pressed["LS down"] = ly < -0.5
        pressed["RS left"] = rx < -0.5
        pressed["RS right"] = rx > 0.5
        pressed["RS up"] = ry > 0.5
        pressed["RS down"] = ry < -0.5
        pressed["LT"] = lt > 0.5
        pressed["RT"] = rt > 0.5
    }

    /// The names setAnalog derives from analog values. The two sources round those values
    /// differently, so one can cross the half-way mark a report earlier than the other.
    static let thresholds: Set = [
        "LS left", "LS right", "LS up", "LS down", "RS left", "RS right", "RS up", "RS down", "LT", "RT",
    ]
}

/// Milliseconds per tick of mach_absolute_time, the clock input events are stamped with.
let msPerTick: Double = {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return Double(info.numer) / Double(info.denom) / 1_000_000
}()

/// For --times: what to add to a mach_absolute_time in ms to get wall-clock ms.
let wallMinusMachMs = Date().timeIntervalSince1970 * 1000 - Double(mach_absolute_time()) * msPerTick
let showTimes = CommandLine.arguments.contains("--times")

/// Prints the changes between consecutive snapshots of one source and tracks analog ranges
/// and timing.
@MainActor
final class Source {
    let name: String
    var last: [String: Bool] = [:]
    var ranges: [String: (min: Double, max: Double)] = [:]
    var updates = 0
    /// HID only, per report, in ms: from its timestamp to now. The timestamp is the one the
    /// driver gives the report: the end of the USB transfer.
    var delays: [Double] = []
    /// Per event, in ms: since the previous event's timestamp.
    var intervals: [Double] = []
    var lastStamp = 0.0
    /// When each button change happened, by name: the report's timestamp for HID, the arrival
    /// time here for GameController.
    var changes: [String: [Double]] = [:]
    /// Per trigger, for the pull in progress: the highest value, how many different values it
    /// went through, and the latest one.
    var pulls: [String: (peak: Double, steps: Int, last: Double)] = [:]

    init(_ name: String) {
        self.name = name
    }

    /// `stampMs` is the event's timestamp and `isUSBTime` says it is the report's, on the
    /// mach_absolute_time clock. GameController's is neither: measured, it has no fixed distance
    /// from the HID report's timestamp, so it is only good for the time between its own events.
    func update(_ snapshot: Snapshot, stampMs: Double, isUSBTime: Bool) {
        let now = Double(mach_absolute_time()) * msPerTick
        // GameController calls once per changed element, so one event can arrive several times.
        if stampMs != lastStamp {
            if isUSBTime {
                delays.append(now - stampMs)
            }
            if lastStamp != 0 {
                intervals.append(stampMs - lastStamp)
            }
            lastStamp = stampMs
        }
        updates += 1
        for (key, down) in snapshot.pressed.sorted(by: { $0.key < $1.key }) where down != (last[key] ?? false) {
            let at = isUSBTime ? stampMs : now
            let time = showTimes ? String(format: " %.3f", at + wallMinusMachMs) : ""
            print("\(name) \(key) \(down ? "down" : "up")\(time)")
            if !Snapshot.thresholds.contains(key) {
                changes["\(key) \(down)", default: []].append(at)
            }
        }
        last = snapshot.pressed
        // One line per trigger pull, printed when the trigger is back at rest: a short-travel
        // trigger and a long-travel one differ in the number of steps.
        for key in ["LT", "RT"] {
            let value = snapshot.axes[key] ?? 0
            let pull = pulls[key] ?? (0, 0, 0)
            if value > 0 {
                pulls[key] = (max(pull.peak, value), pull.steps + (value == pull.last ? 0 : 1), value)
            } else if pull.peak > 0 {
                print(String(format: "\(name) \(key) pull: peak %.3f in %d steps", pull.peak, pull.steps))
                pulls[key] = nil
            }
        }
        for (key, value) in snapshot.axes {
            let range = ranges[key] ?? (value, value)
            ranges[key] = (min(range.min, value), max(range.max, value))
        }
    }

    /// `usbTimes` is the HID source's `changes`, given to the GameController source: its delay
    /// is measured on button changes, from the USB time of a change to its arrival here.
    func summary(usbTimes: [String: [Double]] = [:]) {
        print("\(name) updates: \(updates)")
        for key in ["LX", "LY", "RX", "RY", "LT", "RT"] {
            if let range = ranges[key] {
                print(String(format: "\(name) %@ range %+.3f ... %+.3f", key, range.min, range.max))
            }
        }
        // A change is paired with the HID one by its place in the order, so only where both
        // sources saw the same number of them.
        var sorted = delays
        for (key, times) in changes {
            if let usb = usbTimes[key], usb.count == times.count {
                sorted += zip(times, usb).map { $0 - $1 }
            }
        }
        sorted.sort()
        if !sorted.isEmpty {
            func at(_ share: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] }
            print(
                String(
                    format: "\(name) delay from USB: median %.2f ms, p95 %.2f, p99 %.2f, max %.2f (%d events)",
                    at(0.5), at(0.95), at(0.99), at(1), sorted.count))
        }
        guard !intervals.isEmpty else { return }
        // Idle pauses land in "longer": the controller reports only changes.
        var line = "\(name) time between events:"
        var lower = -Double.infinity
        for (limit, label) in [
            (1.5, "1 ms"), (2.5, "2 ms"), (4.5, "3-4 ms"), (8.5, "5-8 ms"), (16.5, "9-16 ms"), (.infinity, "longer"),
        ] {
            let share = Double(intervals.count { $0 > lower && $0 <= limit }) / Double(intervals.count)
            line += String(format: " %@ %.1f%%,", label, 100 * share)
            lower = limit
        }
        print(line.dropLast())
    }
}

let hid = Source("HID")
let gc = Source("GC ")

// MARK: HID

/// Decodes the 17-byte report described in Driver/RaikiriReport.h.
func hidSnapshot(_ report: UnsafeBufferPointer<UInt8>) -> Snapshot? {
    guard report.count == 17, report[0] == 1 else { return nil }
    func u16(_ at: Int) -> Double { Double(UInt16(report[at]) | UInt16(report[at + 1]) << 8) }
    func stick(_ at: Int) -> Double { (u16(at) - 32768) / 32768 }

    var state = Snapshot()
    state.setAnalog(lx: stick(1), ly: -stick(3), rx: stick(5), ry: -stick(7), lt: u16(9) / 1023, rt: u16(11) / 1023)
    let hat = report[13]
    state.pressed["Dpad up"] = hat == 8 || hat == 1 || hat == 2
    state.pressed["Dpad right"] = hat == 2 || hat == 3 || hat == 4
    state.pressed["Dpad down"] = hat == 4 || hat == 5 || hat == 6
    state.pressed["Dpad left"] = hat == 6 || hat == 7 || hat == 8
    let buttons: [(String, Int, UInt8)] = [
        ("A", 14, 0x01), ("B", 14, 0x02), ("X", 14, 0x08), ("Y", 14, 0x10), ("LB", 14, 0x40), ("RB", 14, 0x80),
        ("View", 15, 0x04), ("Menu", 15, 0x08), ("Guide", 15, 0x10), ("L3", 15, 0x20), ("R3", 15, 0x40),
    ]
    for (name, byte, mask) in buttons {
        state.pressed[name] = report[byte] & mask != 0
    }
    return state
}

func hidString(_ device: IOHIDDevice, _ key: String) -> String {
    guard let value = IOHIDDeviceGetProperty(device, key as CFString) else { return "-" }
    return "\(value)"
}

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x045e, kIOHIDProductIDKey: 0x0b13] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(
    manager,
    { _, _, _, device in
        print(
            "HID device: \(hidString(device, kIOHIDProductKey)), "
                + "manufacturer \(hidString(device, kIOHIDManufacturerKey)), "
                + "transport \(hidString(device, kIOHIDTransportKey)), "
                + "version \(hidString(device, kIOHIDVersionNumberKey)), "
                + "max input report \(hidString(device, kIOHIDMaxInputReportSizeKey))")
    }, nil)
IOHIDManagerRegisterDeviceRemovalCallback(
    manager,
    { _, _, _, _ in
        print("HID device removed")
    }, nil)
// The callbacks below run on the main run loop, which is what assumeIsolated relies on.
IOHIDManagerRegisterInputReportWithTimeStampCallback(
    manager,
    { _, _, _, _, _, report, length, timeStamp in
        if let snapshot = hidSnapshot(UnsafeBufferPointer(start: report, count: length)) {
            MainActor.assumeIsolated {
                hid.update(snapshot, stampMs: Double(timeStamp) * msPerTick, isUSBTime: true)
            }
        } else {
            let bytes = UnsafeBufferPointer(start: report, count: length).map { String(format: "%02x", $0) }
            print("HID unknown report: \(bytes.joined(separator: " "))")
        }
    }, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let opened = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if opened != kIOReturnSuccess {
    print(String(format: "HID open failed: 0x%08x", opened))
}

// MARK: GameController

func gcSnapshot(_ pad: GCExtendedGamepad) -> Snapshot {
    var state = Snapshot()
    state.setAnalog(
        lx: Double(pad.leftThumbstick.xAxis.value), ly: Double(pad.leftThumbstick.yAxis.value),
        rx: Double(pad.rightThumbstick.xAxis.value), ry: Double(pad.rightThumbstick.yAxis.value),
        lt: Double(pad.leftTrigger.value), rt: Double(pad.rightTrigger.value))
    state.pressed["Dpad up"] = pad.dpad.up.isPressed
    state.pressed["Dpad right"] = pad.dpad.right.isPressed
    state.pressed["Dpad down"] = pad.dpad.down.isPressed
    state.pressed["Dpad left"] = pad.dpad.left.isPressed
    state.pressed["A"] = pad.buttonA.isPressed
    state.pressed["B"] = pad.buttonB.isPressed
    state.pressed["X"] = pad.buttonX.isPressed
    state.pressed["Y"] = pad.buttonY.isPressed
    state.pressed["LB"] = pad.leftShoulder.isPressed
    state.pressed["RB"] = pad.rightShoulder.isPressed
    state.pressed["View"] = pad.buttonOptions?.isPressed ?? false
    state.pressed["Menu"] = pad.buttonMenu.isPressed
    state.pressed["Guide"] = pad.buttonHome?.isPressed ?? false
    state.pressed["L3"] = pad.leftThumbstickButton?.isPressed ?? false
    state.pressed["R3"] = pad.rightThumbstickButton?.isPressed ?? false
    return state
}

/// Haptic engines in use; an engine stops when it is released.
var engines: [CHHapticEngine] = []

@MainActor
func attach(_ controller: GCController) {
    if CommandLine.arguments.contains("--rumble"), let engine = controller.haptics?.createEngine(withLocality: .default)
    {
        engines.append(engine)
        controller.extendedGamepad?.buttonA.pressedChangedHandler = { _, _, pressed in
            guard pressed else { return }
            do {
                try engine.start()
                let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: 1)
                let event = CHHapticEvent(
                    eventType: .hapticContinuous, parameters: [intensity], relativeTime: 0, duration: 1)
                try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
                    .start(atTime: CHHapticTimeImmediate)
                print("GC  rumble: playing for 1 s")
            } catch {
                print("GC  rumble failed: \(error)")
            }
        }
    }
    let pad = controller.extendedGamepad
    print(
        "GC  controller: \(controller.vendorName ?? "-"), category \(controller.productCategory), "
            + "extended gamepad \(pad != nil), home button \(pad?.buttonHome != nil), "
            + "haptics \(controller.haptics != nil)")
    // macOS keeps the Home (Guide) button for itself unless the app asks for it.
    pad?.buttonHome?.preferredSystemGestureState = .disabled
    pad?.valueChangedHandler = { pad, _ in
        MainActor.assumeIsolated {
            gc.update(gcSnapshot(pad), stampMs: pad.lastEventTimestamp * 1000, isUSBTime: false)
        }
    }
}

// Without this GameController delivers input only to the frontmost app.
GCController.shouldMonitorBackgroundEvents = true
NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { _ in
    // Not the notification's controller: it cannot cross into the main actor. Attaching again
    // to one that is already attached only replaces its handler.
    MainActor.assumeIsolated {
        for controller in GCController.controllers() {
            attach(controller)
        }
    }
}
NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { _ in
    print("GC  controller disconnected")
}
for controller in GCController.controllers() {
    attach(controller)
}

// MARK: Exit

@MainActor
func finish() -> Never {
    hid.summary()
    gc.summary(usbTimes: hid.changes)
    exit(0)
}

signal(SIGINT, SIG_IGN)
let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
interrupt.setEventHandler { MainActor.assumeIsolated { finish() } }
interrupt.resume()

if let index = CommandLine.arguments.firstIndex(of: "--seconds"), index + 1 < CommandLine.arguments.count,
    let seconds = Double(CommandLine.arguments[index + 1])
{
    Task {
        try? await Task.sleep(for: .seconds(seconds))
        finish()
    }
}

RunLoop.main.run()
