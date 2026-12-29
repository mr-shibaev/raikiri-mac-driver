// The controller's firmware on the Controller pane's title line, and whether ASUS has a newer
// one. The app only tells: it never updates the firmware itself.

import SwiftUI

struct FirmwareNote: View {
    /// The controller's own firmware, as it reports it.
    let firmware: String
    /// The newest firmware ASUS publishes for the controller. Nil until its site has answered.
    @State private var newest: String?
    @State private var warning = false

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: "Firmware \(firmware)").foregroundStyle(.secondary).textSelection(.enabled)
            // Both versions are four numbers with dots between them, so comparing them as
            // numbers in a string puts them in the right order.
            if let newest, newest.compare(firmware, options: .numeric) == .orderedDescending {
                Button("Update on Windows: \(newest)") { warning = true }
                    .buttonStyle(PanelButton(lit: true, small: true))
                    .popover(isPresented: $warning, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Do not update the firmware from a Mac").font(.headline)
                            Text(
                                """
                                This app does not update the firmware, and no update from macOS has been \
                                checked: one that fails can leave the controller unusable. ASUS publishes \
                                its update tool for Windows only, which is why Gear Link on a Mac shows \
                                no update on its Firmware Update page. Update the controller on Windows, \
                                with ASUS Gear Link.
                                """)
                        }
                        .frame(width: 340, alignment: .leading)
                        .padding(16)
                    }
            }
        }
        .task {
            // What Gear Link's Firmware Update page asks its own site for on Windows, by the
            // receiver's USB product ID (7314 is 0x1c92). On a Mac that page asks for
            // .../mac/manifest.json, gets no list (503) and so shows no update. No answer
            // here, or one in another shape: no button.
            guard
                let url = URL(string: "https://gearlink.asus.com/firmware-update-tools/7314/windows/manifest.json"),
                let (data, _) = try? await URLSession.shared.data(from: url),
                let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return }
            newest = manifest["deviceFWVersion"] as? String
        }
    }
}
