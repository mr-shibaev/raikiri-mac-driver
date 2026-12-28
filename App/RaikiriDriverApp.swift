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
    private var check: OSSystemExtensionRequest?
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
    func installIfNeeded() {
        let request = OSSystemExtensionRequest.propertiesRequest(forExtensionWithIdentifier: driverID, queue: .main)
        request.delegate = self
        check = request
        OSSystemExtensionManager.shared.submitRequest(request)
    }

    func request(_ request: OSSystemExtensionRequest, foundProperties properties: [OSSystemExtensionProperties]) {
        let version = bundled?.infoDictionary?["CFBundleVersion"] as? String
        if properties.contains(where: { $0.isEnabled && !$0.isUninstalling && $0.bundleVersion == version }) {
            installed = true
            report("Installed")
        } else if UserDefaults.standard.bool(forKey: "removed") {
            report("Not installed")
        } else {
            activate()
        }
    }

    private func submit(_ request: OSSystemExtensionRequest) {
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
        guard request !== check else { return }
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
                        HStack(spacing: 8) {
                            // Ten parts of 10% each: a part is lit as soon as the charge reaches
                            // into it. Green as a battery is, red when it is about to run out.
                            let charge = battery > 20 ? Color(red: 0.42, green: 0.78, blue: 0.5) : Color.red
                            HStack(spacing: 2) {
                                ForEach(0..<10, id: \.self) { part in
                                    RoundedRectangle(cornerRadius: 2).fill(battery > part * 10 ? charge : Theme.raised)
                                }
                            }
                            .frame(height: 10)
                            if link.settings.charging {
                                Image(systemName: "bolt.fill").font(.caption).foregroundStyle(charge)
                            }
                            Text("\(battery)%").font(.callout.weight(.medium)).monospacedDigit()
                        }
                        .padding(.top, 6)
                        .accessibilityElement()
                        .accessibilityLabel("Battery \(battery) percent\(link.settings.charging ? ", charging" : "")")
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
                        ("Controller", "gamecontroller"), ("Lighting", "sun.max"), ("Driver", "cpu"),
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
                                if pane == name {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.raised)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, -10)
                        .accessibilityAddTraits(pane == name ? .isSelected : [])
                    }
                    Spacer()
                    // The author's page for tips, twice: the code for a phone, the button for
                    // this Mac. Both pictures are the ones Buy Me a Coffee gives out: the page's
                    // own code and the white button from cdn.buymeacoffee.com/buttons/v2.
                    // ponytail: every build has it; a Mac App Store build has to leave it out.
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
                    Button("Refresh", systemImage: "arrow.clockwise") { link.refresh() }
                        .buttonStyle(PanelButton())
                        .disabled(link.deviceName == nil)
                }
                .padding(16)
                .padding(.top, 28)  // the window's own buttons sit above
                .frame(width: 210)
                .background(Theme.well)
                Group {
                    if pane == "Driver" {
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
                        }
                    } else if pane == "Lighting" {
                        LightingView(link: link)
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
            // Nothing works until the driver is allowed, so the pane that says where comes up.
            .onChange(of: installer.waiting) {
                if installer.waiting {
                    pane = "Driver"
                }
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
