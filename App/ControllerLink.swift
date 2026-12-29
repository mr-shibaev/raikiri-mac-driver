// Reads and changes the controller's settings over its settings channel (see
// ControllerSettings.swift), which its 2.4 GHz receiver and the controller on a cable both have.

import AppKit
import IOKit.hid
import Observation

@MainActor
@Observable
final class ControllerLink {
    /// What the controller last reported. A view that changes a setting puts the new value here
    /// at once and sends it with `write`; the read that follows the write confirms or corrects it.
    var settings = ControllerSettings()
    /// The name of what the settings go through, the receiver or the controller on its cable;
    /// nil while neither is plugged in.
    private(set) var deviceName: String?
    /// True while they go through the cable.
    private(set) var wired = false
    /// True once the controller has answered every request: the receiver stays plugged in while
    /// the controller is off.
    private(set) var loaded = false
    /// What the controller last answered to a calibration's ask for raw readings: a trigger's
    /// travel, or a stick's x and y. Empty until the first answer; CalibrationView empties it.
    var raw: [Int] = []
    /// The last commands sent (>) and answers received (<) with their time, the newest last,
    /// for the Diagnostics pane's report.
    @ObservationIgnored private(set) var traffic: [String] = []

    @ObservationIgnored private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    /// What is plugged in: the receiver (0B05:1C92), the controller on its cable (0B05:1C91), or
    /// both. The first one is talked to. The cable goes first: it is the controller itself,
    /// while the receiver stays plugged in with the controller off or in wired mode.
    @ObservationIgnored private var devices: [IOHIDDevice] = [] {
        didSet {
            deviceName = devices.first.map {
                IOHIDDeviceGetProperty($0, kIOHIDProductKey as CFString) as? String ?? "Controller"
            }
            wired =
                devices.first.flatMap { IOHIDDeviceGetProperty($0, kIOHIDProductIDKey as CFString) as? Int } == 0x1c91
        }
    }
    @ObservationIgnored private var pending: ArraySlice<[UInt8]> = []
    /// Runs from a request's going out until any answer comes, see `sendNext`.
    @ObservationIgnored private var deadline: Task<Void, Never>?

    init() {
        // The link lives as long as the app, so the callbacks can hold it unretained. They run on
        // the main run loop, which is what assumeIsolated relies on.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatchingMultiple(
            manager,
            [0x1c92, 0x1c91].map { [kIOHIDVendorIDKey: 0x0b05, kIOHIDProductIDKey: $0] } as CFArray)
        IOHIDManagerRegisterDeviceMatchingCallback(
            manager,
            { context, _, _, device in
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    let cable = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int == 0x1c91
                    link.devices.insert(device, at: cable ? 0 : link.devices.count)
                    if link.devices.first == device {
                        link.refresh()
                    }
                }
            }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(
            manager,
            { context, _, _, device in
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    let talkedTo = link.devices.first == device
                    link.devices.removeAll { $0 == device }
                    guard talkedTo else { return }
                    // The settings stay as they were: the cards go away on `loaded`, but their
                    // sliders are asked for a value once more before that, and emptied settings
                    // crashed there. The next connection reads every one of them again. A change
                    // that did not go out is dropped, not kept for it. If the other one is still
                    // plugged in, the next tick reads the settings through it.
                    link.gone()
                }
            }, context)
        IOHIDManagerRegisterInputReportCallback(
            manager,
            { context, _, sender, _, id, report, length in
                guard id == 0xb0, length > 1 else { return }
                // The first byte is the report ID, the answer follows it.
                let answer = Array(UnsafeBufferPointer(start: report, count: length).dropFirst())
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    // Only what the one talked to says: the receiver answers another program's
                    // asks too while the controller is on its cable.
                    if let first = link.devices.first, sender == Unmanaged.passUnretained(first).toOpaque() {
                        link.receive(answer)
                    }
                }
            }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, 0)
        // The charge and the charging cable change by themselves, so the power page is asked for
        // again every few seconds while the app is in front and nothing else is going out. The
        // same ask notices a controller that stopped answering, see `sendNext`, and the tick
        // asks for everything again until it is back.
        // Asking does not keep the controller awake: it was seen to fall asleep while asked.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
        // Nothing is asked while another app is in front, and the controller can fall asleep
        // meanwhile: ask at once on coming back, not at the timer's next tick.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
    }

    /// Puts a command or an answer into `traffic`, without its trailing zeros. A calibration's
    /// asks for raw readings and their answers, twenty a second, are left out: they would push
    /// everything else out of the two hundred lines kept.
    private func note(_ mark: String, _ bytes: [UInt8]) {
        guard ![ControllerSettings.rawTrigger, ControllerSettings.rawStick].contains(where: { bytes.starts(with: $0) })
        else { return }
        let used = bytes.prefix((bytes.lastIndex { $0 != 0 } ?? 0) + 1)
        let time = Date.now.formatted(
            Date.ISO8601FormatStyle(timeZone: .current).time(includingFractionalSeconds: true))
        traffic = (traffic + ["\(time) \(mark) " + used.map { String(format: "%02x", $0) }.joined(separator: " ")])
            .suffix(200)
    }

    /// One answer of the controller. Apart from `init` only to keep that one short.
    private func receive(_ answer: [UInt8]) {
        note("<", answer)
        // Any answer, also one to another program's ask, says the controller is there.
        deadline?.cancel()
        deadline = nil
        if answer.starts(with: [0xff, 0xaa]) {
            // What the receiver says in place of a controller that fell asleep: seen for the
            // triggers' ranges, while the charge and the firmware it went on answering by itself.
            // Changes still waiting are dropped; the tick reads what the controller really has
            // once it is back.
            gone()
            return
        }
        let raw = [ControllerSettings.rawTrigger, ControllerSettings.rawStick].contains { answer.starts(with: $0) }
        if raw, answer.count >= 8 {
            self.raw = [Int(answer[4]) | Int(answer[5]) << 8, Int(answer[6]) | Int(answer[7]) << 8]
            return
        }
        // Another program (Gear Link in a browser) can be asking too, and its answers arrive
        // here as well: only the answer to our own request moves the queue on.
        guard settings.apply(answer, wired: wired), let request = pending.first, answer.starts(with: request) else {
            return
        }
        pending.removeFirst()
        loaded = loaded || pending.isEmpty
        sendNext()
    }

    /// The controller does not answer through the one talked to: its settings go off the screen,
    /// what was waiting to go out is dropped, and the next tick asks through the other one if
    /// both are plugged in. It is the one that answers when the first is a receiver whose
    /// controller is on its cable.
    private func gone() {
        loaded = false
        pending = []
        if devices.count > 1 {
            devices.append(devices.removeFirst())
        }
    }

    /// The timer's tick, see `init`. Apart from it only to keep `init` short.
    private func tick() {
        guard NSApp.isActive, !devices.isEmpty else { return }
        if !loaded {
            refresh()
            return
        }
        if pending.isEmpty {
            // The charge, and the triggers' ranges: the receiver answers the first by itself
            // while the controller sleeps, but not the second.
            pending = [ControllerSettings.requests[0], ControllerSettings.requests[2]]
        }
        // A request still first here lost its answer while another program's answers kept the
        // deadline from running out: ask again. A change moves on by itself.
        if pending.first?.first == 0x12 {
            sendNext()
        }
    }

    /// Asks for every setting again, one request at a time: the next one goes out when the
    /// previous one is answered.
    func refresh() {
        write([])
    }

    /// Has the controller use another of its profiles and reads that profile's settings.
    func selectProfile(_ profile: Int) {
        settings.profile = profile
        write([], after: [ControllerSettings.selectProfile(profile)])
    }

    /// Sends changes to the controller, has it save them, sends `after` and reads everything
    /// back. With no changes there is no save: `after` alone goes out, or nothing, a plain refresh.
    func write(_ changes: [[UInt8]], after: [[UInt8]] = []) {
        // Changes still waiting to go out stay in the queue; requests are simply asked again.
        let unsent = pending.prefix { $0.first != 0x12 }
        let saved = (changes.isEmpty ? [] : changes + [ControllerSettings.save]) + after
        pending = (unsent + saved + ControllerSettings.requests)[...]
        if unsent.isEmpty {
            sendNext()
        }
    }

    /// Sends one command right now, past the queue: a calibration's start, its stop and its
    /// asks for raw readings, which go out many times a second.
    func send(_ command: [UInt8]) {
        guard let device = devices.first else { return }
        note(">", command)
        let report = [0xb0] + command + [UInt8](repeating: 0, count: 63 - command.count)
        if IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0xb0, report, report.count) != kIOReturnSuccess {
            loaded = false
        }
    }

    private func sendNext() {
        guard let request = pending.first else { return }
        send(request)
        if request.first != 0x12 {
            // ponytail: a change is not waited on, the next thing goes out 300 ms later. Wait for the
            // controller's echo of the change if that ever proves too short.
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                if pending.first == request {
                    pending.removeFirst()
                    sendNext()
                }
            }
        } else if deadline == nil {
            // An answer takes about 10 ms. None at all within a second: the controller is off,
            // asleep or out of reach. Its settings go off the screen, so that nothing is changed
            // there that it does not get; the changes made in that second are dropped, and what
            // it really has is read once it is back.
            // ponytail: one lost answer already counts as gone, until the timer's next tick; ask
            // a second time first if the screen is ever seen to blink.
            deadline = Task {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled {
                    deadline = nil
                    gone()
                }
            }
        }
    }
}
