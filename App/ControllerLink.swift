// Reads and changes the controller's settings over the settings channel of its 2.4 GHz receiver
// (see ControllerSettings.swift). Whether the cable has the same channel is not known yet.

import AppKit
import IOKit.hid
import Observation

@MainActor
@Observable
final class ControllerLink {
    /// What the controller last reported. A view that changes a setting puts the new value here
    /// at once and sends it with `write`; the read that follows the write confirms or corrects it.
    var settings = ControllerSettings()
    /// The receiver's own name, nil while it is not plugged in.
    private(set) var deviceName: String?
    /// True once the controller has answered every request: the receiver stays plugged in while
    /// the controller is off.
    private(set) var loaded = false

    @ObservationIgnored private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    @ObservationIgnored private var device: IOHIDDevice?
    @ObservationIgnored private var pending: ArraySlice<[UInt8]> = []

    init() {
        // The link lives as long as the app, so the callbacks can hold it unretained. They run on
        // the main run loop, which is what assumeIsolated relies on.
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x0b05, kIOHIDProductIDKey: 0x1c92] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(
            manager,
            { context, _, _, device in
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    link.device = device
                    link.deviceName =
                        IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Receiver"
                    link.refresh()
                }
            }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(
            manager,
            { context, _, _, _ in
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    link.device = nil
                    link.deviceName = nil
                    link.loaded = false
                    link.settings = ControllerSettings()
                    // A change that did not go out is dropped, not kept for the next connection.
                    link.pending = []
                }
            }, context)
        IOHIDManagerRegisterInputReportCallback(
            manager,
            { context, _, _, _, id, report, length in
                guard id == 0xb0, length > 1 else { return }
                // The first byte is the report ID, the answer follows it.
                let answer = Array(UnsafeBufferPointer(start: report, count: length).dropFirst())
                let link = Unmanaged<ControllerLink>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated {
                    // Another program (Gear Link in a browser) can be asking too, and its answers
                    // arrive here as well: only the answer to our own request moves the queue on.
                    guard link.settings.apply(answer), let request = link.pending.first, answer.starts(with: request)
                    else { return }
                    link.pending.removeFirst()
                    link.loaded = link.loaded || link.pending.isEmpty
                    link.sendNext()
                }
            }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, 0)
        // The charge and the charging cable change by themselves, so the power page is asked for
        // again every few seconds while the app is in front and nothing else is going out.
        // ponytail: whether asking keeps the controller from falling asleep is not known; stop
        // while it is idle if it turns out to.
        let power = ControllerSettings.requests[0]
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard NSApp.isActive, self.loaded, self.pending.allSatisfy({ $0 == power }) else { return }
                self.pending = [power]
                self.sendNext()
            }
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
        // ponytail: no timeout and no polling, so a controller that turns off keeps its last
        // values on screen until the next refresh. Poll once it is known that asking does not
        // keep the controller awake.
        // Changes still waiting to go out stay in the queue; requests are simply asked again.
        let unsent = pending.prefix { $0.first != 0x12 }
        let saved = (changes.isEmpty ? [] : changes + [ControllerSettings.save]) + after
        pending = (unsent + saved + ControllerSettings.requests)[...]
        if unsent.isEmpty {
            sendNext()
        }
    }

    private func sendNext() {
        guard let device, let request = pending.first else { return }
        let report = [0xb0] + request + [UInt8](repeating: 0, count: 63 - request.count)
        if IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0xb0, report, report.count) != kIOReturnSuccess {
            loaded = false
        }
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
        }
    }
}
