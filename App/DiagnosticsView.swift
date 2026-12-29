// The Diagnostics pane: a report to copy into an issue when something does not work. It is put
// together on the Mac and goes nowhere by itself.

import AppKit
import GameController
import SwiftUI

struct DiagnosticsView: View {
    let link: ControllerLink
    let installer: Installer
    @State private var report = ""
    @State private var working = false

    /// Puts the report together: the versions, what the app knows about the driver and the
    /// controller, the last commands exchanged with the controller, and the driver's own lines
    /// in the system log.
    private func generate() async {
        working = true
        defer { working = false }
        let info = Bundle.main.infoDictionary
        var settings = ""
        dump(link.settings, to: &settings)
        #if APPSTORE
            // `log` refuses a sandboxed app ("Cannot run while sandboxed"), so the report asks
            // for the lines instead.
            let log = [
                "Not in a report from the App Store build. Run this in Terminal and add what it prints:",
                "log show --last 5m --predicate 'eventMessage CONTAINS \"Raikiri: \"'",
            ]
        #else
            // The same lines the README has one read by hand. `log` may refuse an account that is
            // not an administrator; what it says instead goes into the report as it is.
            let log = await Task.detached {
                let process = Process()
                let pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
                process.arguments = [
                    "show", "--last", "5m", "--style", "compact", "--predicate", "eventMessage CONTAINS \"Raikiri: \"",
                ]
                process.standardOutput = pipe
                process.standardError = pipe
                guard (try? process.run()) != nil else { return ["log did not start"] }
                let text = String(bytes: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return text.split(separator: "\n").suffix(150).map(String.init)
            }.value
        #endif
        let controllers = GCController.controllers().map { "\($0.vendorName ?? "unnamed") (\($0.productCategory))" }
        report =
            ([
                "RaikiriDriver \(info?["CFBundleShortVersionString"] ?? "-") (\(info?["CFBundleVersion"] ?? "-"))",
                "macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)",
                "Driver extension: \(installer.status); installed: \(installer.installed)",
                "Settings go through: "
                    + (link.deviceName.map { "\($0), \(link.wired ? "cable" : "receiver")" } ?? "nothing plugged in"),
                "Controller answers: \(link.loaded)",
                "Game controllers macOS sees: \(controllers.isEmpty ? "none" : controllers.joined(separator: ", "))",
                "", "Settings as last read:", settings,
                "Last commands sent (>) and answers received (<):",
            ] + link.traffic + ["", "Driver log, last five minutes:"] + log)
            .joined(separator: "\n")
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }

    var body: some View {
        Page(title: "Diagnostics") {
            VStack(alignment: .leading, spacing: 12) {
                Card(title: "Report a problem") {
                    Text(
                        """
                        If something does not work, tell the author on GitHub, the site where this driver \
                        lives. It takes a free GitHub account.
                        """)
                    // The names in bold are the ones on the form in .github/ISSUE_TEMPLATE/problem.yml.
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1. Press **Create an issue on GitHub**: it copies a report and opens a form.")
                        Text("2. Sign in to GitHub if it asks, or sign up.")
                        Text("3. In **What does not work**, say in your own words what you did and what went wrong.")
                        Text("4. Choose how the controller is connected.")
                        Text("5. Click into **Report from the app** and press Command-V: that pastes the report.")
                        Text("6. Press the green button at the bottom of the form.")
                    }
                    Text(
                        """
                        The report holds the versions, what the app knows about the driver and the \
                        controller, the last commands the app exchanged with the controller and the \
                        driver's lines in the system log of the last five minutes. It names no person and \
                        no account, and it leaves the Mac only when you paste it somewhere.
                        """
                    )
                    .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button(working ? "Working..." : "Generate report") { Task { await generate() } }
                            .buttonStyle(PanelButton(lit: true))
                            .disabled(working)
                        Button("Copy", action: copy).buttonStyle(PanelButton()).disabled(report.isEmpty)
                        // The report is too long for a link, so it goes to the clipboard and the
                        // page for a new issue opens: paste it there.
                        Button {
                            Task {
                                if report.isEmpty {
                                    await generate()
                                }
                                copy()
                                let repository = "https://github.com/mr-shibaev/raikiri-mac-driver"
                                if let page = URL(string: repository + "/issues/new?template=problem.yml") {
                                    NSWorkspace.shared.open(page)
                                }
                            }
                        } label: {
                            Label {
                                Text("Create an issue on GitHub")
                            } icon: {
                                Image("GitHubMark").resizable().frame(width: 16, height: 16)
                            }
                        }
                        .buttonStyle(PanelButton())
                        .help("Copies the report and opens the page for a new issue: paste the report there")
                    }
                }
                if !report.isEmpty {
                    Card(title: "The report") {
                        ScrollView {
                            Text(report).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 520)
                    }
                }
            }
            // As wide as the Power pane's cards.
            .frame(maxWidth: 720)
        }
    }
}
