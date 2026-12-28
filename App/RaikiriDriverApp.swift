// Installs and removes the Raikiri driver extension embedded in this app, and shows the
// controller's settings.
//
// Window: the controller's settings and live input, and a Driver pane with two buttons. On its
// start the app installs the driver by itself when macOS has none or another version.
// Command line, for scripts:
//   RaikiriDriver.app/Contents/MacOS/RaikiriDriver activate | deactivate
// prints each status line and exits when macOS finishes the request (status 1 on failure).

import GameController
import Observation
import SwiftUI
import SystemExtensions

/// The driver's bundle ID is the app's own ID plus ".driver" (see project.yml).
let driverID = Bundle.main.bundleIdentifier! + ".driver"
let command = CommandLine.arguments.dropFirst().first

/// macOS calls the delegate on the main queue, which is the queue every request is given.
@MainActor
@Observable
final class Installer: NSObject, @MainActor OSSystemExtensionRequestDelegate {
    private(set) var status = "Driver: \(driverID)"
    /// macOS is waiting for the user to allow the driver in System Settings.
    private(set) var waiting = false
    /// macOS has this app's version of the driver.
    private(set) var installed = false
    private var replaced = false
    /// The last question about what is installed that may install the driver.
    private var check: OSSystemExtensionRequest?
    /// The last request to install or remove the driver.
    private var acting: OSSystemExtensionRequest?
    /// The driver inside this app.
    private let bundled = Bundle(
        url: Bundle.main.bundleURL.appending(path: "Contents/Library/SystemExtensions/\(driverID).dext"))

    func activate() {
        UserDefaults.standard.set(false, forKey: "removed")
        submit(.activationRequest(forExtensionWithIdentifier: driverID, queue: .main))
    }

    func deactivate() {
        // Remembered, so that the next start does not install the driver again.
        UserDefaults.standard.set(true, forKey: "removed")
        submit(.deactivationRequest(forExtensionWithIdentifier: driverID, queue: .main))
    }

    /// Installs the driver when macOS has none or has another version than the one inside this
    /// app: on the first start and after an update. Not after the user removed it here.
    /// Without `install` it only looks whether the driver's switch in System Settings is on:
    /// the switch can be turned off and on at any time.
    func installIfNeeded(install: Bool = true) {
        let request = OSSystemExtensionRequest.propertiesRequest(forExtensionWithIdentifier: driverID, queue: .main)
        request.delegate = self
        if install {
            check = request
        }
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func request(_ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]) {
        let version = bundled?.infoDictionary?["CFBundleVersion"] as? String
        let mine = properties.filter { !$0.isUninstalling && $0.bundleVersion == version }
        if mine.contains(where: \.isEnabled) {
            installed = true
            waiting = false
            report("Installed")
        } else if !mine.isEmpty {
            // macOS has this version, but its switch in System Settings is off or was never
            // turned on. An activation request finishes as done then and changes nothing, so
            // the only way to learn that the switch went on is to ask again.
            installed = true
            waiting = true
            report("Waiting for approval: System Settings > General > Login Items & Extensions > Driver Extensions")
            Task {
                try? await Task.sleep(for: .seconds(2))
                installIfNeeded(install: false)
            }
        } else if UserDefaults.standard.bool(forKey: "removed") {
            report("Not installed")
        } else if request === check {
            activate()
        }
    }

    private func submit(_ request: OSSystemExtensionRequest) {
        acting = request
        request.delegate = self
        report("Request sent")
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    private func report(_ text: String) {
        status = text
        print(text)
    }

    private func finish(_ text: String, failed: Bool) {
        report(text)
        if command != nil {
            exit(failed ? 1 : 0)
        }
    }

    func request(
        _ request: OSSystemExtensionRequest,
        actionForReplacingExtension existing: OSSystemExtensionProperties,
        withExtension ext: OSSystemExtensionProperties
    ) -> OSSystemExtensionRequest.ReplacementAction {
        report("Replacing version \(existing.bundleVersion) with \(ext.bundleVersion)")
        replaced = true
        return .replace
    }

    func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        waiting = true
        report("Waiting for approval: System Settings > General > Login Items & Extensions > Driver Extensions")
    }

    func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        // The question about what is installed is answered in foundProperties.
        guard request === acting else { return }
        waiting = false
        // Which of the two it was: `activate` and `deactivate` note it down.
        installed = !UserDefaults.standard.bool(forKey: "removed")
        var text =
            (installed ? "Installed" : "Removed") + (result == .completed ? "" : ", takes effect after a restart")
        // The replaced version keeps a device until the device reconnects, so reconnect every
        // device in the driver's table (IOKitPersonalities in its Info.plist).
        if replaced, result == .completed {
            let devices = bundled?.infoDictionary?["IOKitPersonalities"] as? [String: [String: Any]]
            let failed = devices?.values.contains {
                raikiri_usb_reenumerate(Int32($0["idVendor"] as? Int ?? 0), Int32($0["idProduct"] as? Int ?? 0)) < 0
            }
            if failed ?? true {
                text =
                    "Installed. Unplug the controller or its receiver and plug it back in to switch to the new version"
            }
        }
        finish(text, failed: false)
        // "Done" does not say that the driver's switch is on: look.
        if installed, result == .completed {
            installIfNeeded(install: false)
        }
    }

    func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        let error = error as NSError
        waiting = false
        finish("Failed: \(error.localizedDescription) (\(error.domain) \(error.code))", failed: true)
    }
}

@main
struct RaikiriDriverApp: App {
    private let installer = Installer()
    private let link = ControllerLink()
    @State private var pane = "Controller"
    /// The pane of the menu the pointer is over.
    @State private var pointed: String?

    // The command runs from here, not from the window's onAppear: onAppear did not fire when
    // the app was started from a script.
    init() {
        setvbuf(stdout, nil, _IOLBF, 0)
        // The picture follows the controller also while another app is in front.
        GCController.shouldMonitorBackgroundEvents = true
        switch command {
        case "activate": installer.activate()
        case "deactivate": installer.deactivate()
        default: installer.installIfNeeded()
        }
    }

    var body: some Scene {
        Window("Raikiri Driver", id: "main") {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    // Which controller this is and whether it answers, before anything else.
                    Text(link.deviceName ?? "No receiver").font(.body.weight(.semibold)).fontWidth(.expanded)
                    HStack(spacing: 6) {
                        Circle().fill(link.loaded ? .green : .white.opacity(0.3)).frame(width: 7, height: 7)
                        Text(
                            link.loaded
                                ? "Connected"
                                : link.deviceName == nil ? "Plug in the receiver" : "Waiting for an answer"
                        )
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
                    if link.loaded, let battery = link.settings.battery {
                        BatteryBar(battery: battery, charging: link.settings.charging).padding(.top, 6)
                    }
                    if link.loaded, let active = link.settings.profile,
                        ControllerSettings.profileNames.indices.contains(active)
                    {
                        Text("Profile").font(.callout).foregroundStyle(.secondary).padding(.top, 14)
                        Dropdown(
                            title: ControllerSettings.profileNames[active], names: ControllerSettings.profileNames,
                            chosen: active
                        ) { link.selectProfile($0) }
                        .accessibilityLabel("Profile: \(ControllerSettings.profileNames[active])")
                    }
                    Spacer().frame(height: 18)
                    let panes = [
                        ("Controller", "gamecontroller"), ("Lighting", "sun.max"), ("Power", "battery.75percent"),
                        ("Calibration", "scope"), ("Driver", "cpu"), ("Diagnostics", "stethoscope"),
                    ]
                    ForEach(panes, id: \.0) { name, icon in
                        Button {
                            pane = name
                        } label: {
                            Label {
                                Text(name)
                            } icon: {
                                // The symbols differ in width: each sits in the middle of the same
                                // space, so that the names after them start on one line.
                                Image(systemName: icon).foregroundStyle(pane == name ? Theme.accent : .secondary)
                                    .frame(width: 24)
                            }
                            .foregroundStyle(pane == name ? .primary : .secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background {
                                if pane == name || pointed == name {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Theme.raised.opacity(pane == name ? 1 : 0.5))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .pointerStyle(.link)
                        .onHover { inside in pointed = inside ? name : pointed == name ? nil : pointed }
                        .padding(.horizontal, -10)
                        .accessibilityAddTraits(pane == name ? .isSelected : [])
                    }
                    Spacer()
                    // The author's page for tips, twice: the code for a phone, the button for
                    // this Mac. Both pictures are the ones Buy Me a Coffee gives out: the page's
                    // own code and the white button from cdn.buymeacoffee.com/buttons/v2.
                    // The Mac App Store build has tips as in-app purchases instead.
                    #if APPSTORE
                        TipJar().padding(.bottom, 12)
                    #else
                        if let page = URL(string: "https://buymeacoffee.com/shibaev") {
                            Image("BuyMeACoffee").resizable().scaledToFit()
                                .padding(8)
                                .background(.white, in: RoundedRectangle(cornerRadius: 10))
                                .frame(width: 132)
                                .frame(maxWidth: .infinity)
                                .accessibilityLabel("QR code of the author's Buy Me a Coffee page")
                                .padding(.bottom, 14)
                            Link(destination: page) {
                                Image("BuyMeACoffeeButton").resizable().scaledToFit()
                                    .background(.white, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .pointerStyle(.link)
                            .accessibilityLabel("Buy me a coffee")
                            .help("The driver is free. Opens the author's page for tips in the browser.")
                            .padding(.bottom, 12)
                        }
                    #endif
                    Button("Refresh", systemImage: "arrow.clockwise") { link.refresh() }
                        .buttonStyle(PanelButton())
                        .disabled(link.deviceName == nil)
                }
                .padding(16)
                .padding(.top, 28)  // the window's own buttons sit above
                .frame(width: 210)
                .background(Theme.well)
                Group {
                    if installer.waiting {
                        // Nothing works until the driver is allowed, so every pane gives way to
                        // where and how to allow it. It goes away once macOS reports the driver in.
                        Page(title: "Allow the driver") {
                            VStack(alignment: .leading, spacing: 14) {
                                Text(
                                    "macOS runs a new driver only after you allow it. "
                                        + "Until then games do not see the controller."
                                )
                                .foregroundStyle(.secondary)
                                let steps = [
                                    "Press the button below. System Settings opens at General > "
                                        + "Login Items & Extensions > Driver Extensions.",
                                    "Turn on the switch next to RaikiriDriver.app.",
                                    "If macOS asks, confirm with your password or Touch ID, then press Done.",
                                ]
                                ForEach(steps.indices, id: \.self) { step in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Text("\(step + 1)").fontWeight(.semibold).monospacedDigit().foregroundStyle(
                                            Theme.accent)
                                        Text(steps[step])
                                    }
                                }
                                // The address System Settings gives its list of driver extensions.
                                if let list = URL(
                                    string: "x-apple.systempreferences:com.apple.ExtensionsPreferences"
                                        + "?extensionPointIdentifier="
                                        + "com.apple.system_extension.driver_extension.extension-point"
                                ) {
                                    Link("Open System Settings", destination: list)
                                        .buttonStyle(PanelButton(lit: true))
                                        .pointerStyle(.link)
                                        .padding(.top, 6)
                                }
                                Text("This page closes by itself once the driver is allowed.")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .font(.title3)
                            .frame(maxWidth: 560, alignment: .leading)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } else if pane == "Driver" {
                        Page(title: "Driver") {
                            VStack(spacing: 12) {
                                let info = Bundle.main.infoDictionary
                                let version = info?["CFBundleShortVersionString"] as? String ?? "-"
                                let build = info?["CFBundleVersion"] as? String ?? "-"
                                Card(title: "About") {
                                    Text("Raikiri Driver").font(.title2.weight(.semibold)).fontWidth(.expanded)
                                    Text("Version \(version), build \(build)").textSelection(.enabled)
                                    Text(
                                        "An unofficial driver for the ASUS ROG Raikiri II. "
                                            + "Not affiliated with ASUS, Microsoft or Apple."
                                    )
                                    .foregroundStyle(.secondary)
                                    // GitHub's own mark, from github.githubassets.com/favicons.
                                    if let page = URL(string: "https://github.com/mr-shibaev/raikiri-mac-driver") {
                                        Link(destination: page) {
                                            Label {
                                                Text("GitHub")
                                            } icon: {
                                                Image("GitHubMark").resizable().frame(width: 16, height: 16)
                                            }
                                        }
                                        .buttonStyle(PanelButton())
                                        .pointerStyle(.link)
                                        .help("The driver's source code and its issues")
                                    }
                                }
                                // The app installs and updates the driver by itself, so there is
                                // one button: the way back from where the driver is now.
                                Card(title: "Driver extension") {
                                    Text(installer.status).font(.title3.weight(.semibold)).textSelection(.enabled)
                                    Text(driverID).foregroundStyle(.secondary).textSelection(.enabled)
                                    if installer.installed {
                                        Button("Uninstall driver") { installer.deactivate() }.buttonStyle(PanelButton())
                                    } else {
                                        Button("Install driver") { installer.activate() }
                                            .buttonStyle(PanelButton(lit: true))
                                    }
                                }
                            }
                            // As wide as the Power pane's cards.
                            .frame(maxWidth: 720)
                        }
                    } else if pane == "Lighting" {
                        LightingView(link: link)
                    } else if pane == "Power" {
                        PowerView(link: link)
                    } else if pane == "Calibration" {
                        CalibrationView(link: link)
                    } else if pane == "Diagnostics" {
                        DiagnosticsView(link: link, installer: installer)
                    } else {
                        ControllerView(link: link)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
            }
            .preferredColorScheme(.dark)
            // The smallest window in which the picture between the side cards is still about
            // 400 wide and the three rows of the Controller pane fit without scrolling.
            .frame(minWidth: 1380, minHeight: 780)
            // The driver's switch may have been turned off while the app was in the back.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                installer.installIfNeeded(install: false)
            }
        }
        .windowStyle(.hiddenTitleBar)
        // The window opens as large as the screen allows, as after a double click on its title,
        // every time: the size it was closed at is not kept.
        .defaultWindowPlacement { _, context in
            WindowPlacement(size: context.defaultDisplay.visibleRect.size)
        }
        .restorationBehavior(.disabled)
    }
}
