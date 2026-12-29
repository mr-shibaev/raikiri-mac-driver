// What every pane gives way to while the driver cannot work: it was removed from this Mac, or
// macOS waits for it to be allowed. Apart from RaikiriDriverApp.swift only for that file's length.

import SwiftUI

struct DriverGate: View {
    let installer: Installer

    var body: some View {
        if installer.waiting {
            // Nothing works until the driver is allowed, so every pane gives way to where and
            // how to allow it. It goes away once macOS reports the driver in.
            Page(title: "Allow the driver") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("macOS runs a new driver only after you allow it. Until then games do not see the controller.")
                        .foregroundStyle(.secondary)
                    let steps = [
                        "Press the button below. System Settings opens at General > "
                            + "Login Items & Extensions > Driver Extensions.",
                        "Turn on the switch next to RaikiriDriver.app.",
                        "If macOS asks, confirm with your password or Touch ID, then press Done.",
                    ]
                    ForEach(steps.indices, id: \.self) { step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(step + 1)").fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.accent)
                            Text(steps[step])
                        }
                    }
                    // The address System Settings gives its list of driver extensions.
                    if let list = URL(
                        string: "x-apple.systempreferences:com.apple.ExtensionsPreferences"
                            + "?extensionPointIdentifier=com.apple.system_extension.driver_extension.extension-point"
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
        } else {
            // The app installs the driver by itself, so it is missing only after it was removed
            // here, or when macOS refused it: the last word of macOS on that stands under the
            // button.
            Page(title: "Install the driver") {
                VStack(alignment: .leading, spacing: 14) {
                    Text(
                        "This app's driver is not installed, so games do not see the controller "
                            + "and there is nothing to set up here until it is."
                    )
                    .foregroundStyle(.secondary)
                    Button("Install driver") { installer.activate() }
                        .buttonStyle(PanelButton(lit: true))
                        .padding(.top, 6)
                    Text(installer.status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
                .font(.title3)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
