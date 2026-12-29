// Power: the battery, when the lights warn of a low one, and when an idle controller goes to
// sleep. The two settings are the controller's own: every profile has the same.

import SwiftUI

/// The battery as ten parts of 10% each: a part is lit as soon as the charge reaches into it.
/// Green as a battery is, red when it is about to run out; a bolt while the cable is in.
struct BatteryBar: View {
    let battery: Int
    let charging: Bool
    var height = 10.0

    var body: some View {
        let charge = battery > 20 ? Theme.good : Color.red
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(0..<10, id: \.self) { part in
                    // A part stands for ten percent and is lit as far as the charge reaches
                    // into it: at 85% the ninth is lit by half.
                    let lit = min(max(Double(battery - (part * 10)) / 10, 0), 1)
                    RoundedRectangle(cornerRadius: 2).fill(
                        LinearGradient(
                            stops: [.init(color: charge, location: lit), .init(color: Theme.raised, location: lit)],
                            startPoint: .leading, endPoint: .trailing))
                }
            }
            .frame(height: height)
            if charging {
                Image(systemName: "bolt.fill").font(.caption).foregroundStyle(charge)
            }
            Text("\(battery)%").font(.callout.weight(.medium)).monospacedDigit()
        }
        .accessibilityElement()
        .accessibilityLabel("Battery \(battery) percent\(charging ? ", charging" : "")")
    }
}

struct PowerView: View {
    @Bindable var link: ControllerLink

    /// The two settings go out in one command, so a change of one sends the other as it is.
    private func set(sleep: Int? = nil, alert: Int? = nil) {
        guard let sleep = sleep ?? link.settings.sleep, let alert = alert ?? link.settings.lowBatteryAlert
        else { return }
        link.settings.sleep = sleep
        link.settings.lowBatteryAlert = alert
        link.write([ControllerSettings.setPower(sleep: sleep, alert: alert)])
    }

    /// One of the two settings as a card: its choices in a row and its own reset, which
    /// chooses what the controller ships with.
    private func setting(
        _ title: String, _ about: String, names: [String], chosen: Int?, factory: Int?,
        choose: @escaping (Int) -> Void
    ) -> some View {
        Card(title: title) {
            Text(about).foregroundStyle(.secondary)
            Tabs(names: names, selection: Binding(get: { chosen ?? -1 }, set: choose))
        }
        .overlay(alignment: .topTrailing) {
            Button("Reset") {
                if let factory {
                    choose(factory)
                }
            }
            .buttonStyle(PanelButton(small: true))
            .help("Puts this back to what the controller ships with")
            .accessibilityLabel("Reset: \(title)")
            // On the title's line, its right edge on the card's content edge.
            .padding(.top, 12)
            .padding(.trailing, 16)
        }
    }

    var body: some View {
        Page(title: "Power") {
            if !link.loaded {
                Waiting(receiver: link.deviceName != nil)
            } else {
                VStack(spacing: 12) {
                    if let battery = link.settings.battery {
                        Card(title: "Battery") {
                            BatteryBar(battery: battery, charging: link.settings.charging, height: 22)
                            Text(link.settings.charging ? "The charging cable is in." : "Running on the battery.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    setting(
                        "Low battery alert", "The lights blink when the battery falls to this.",
                        names: ControllerSettings.alerts.map { $0 == 0 ? "Never" : "\($0)%" },
                        chosen: ControllerSettings.alerts.firstIndex { $0 == link.settings.lowBatteryAlert },
                        factory: ControllerSettings.alerts.firstIndex(of: ControllerSettings.factoryAlert)
                    ) { set(alert: ControllerSettings.alerts[$0]) }
                    setting(
                        "Sleep", "The controller goes to sleep after it was left alone this long.",
                        names: ControllerSettings.sleepTimes.map(\.name),
                        chosen: ControllerSettings.sleepTimes.firstIndex { $0.code == link.settings.sleep },
                        factory: ControllerSettings.sleepTimes.firstIndex { $0.code == ControllerSettings.factorySleep }
                    ) { set(sleep: ControllerSettings.sleepTimes[$0].code) }
                }
                // Under the title, not in the middle: three short cards read from the left.
                .frame(maxWidth: 720)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            link.refresh()
        }
    }
}
