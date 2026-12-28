// Lighting: the controller's three lights, a strip along each grip and the maker's logo. They are
// set all at once or one by one, and the picture shows them the way they are set.

import SwiftUI

struct LightingView: View {
    @Bindable var link: ControllerLink
    /// The light being set: 0 is all three as one, 1...3 one of `ControllerSettings.zoneNames`.
    @State private var zone = 0
    /// Sends a color picked in the system's color panel once the picking pauses.
    @State private var sending: Task<Void, Never>?
    /// What each profile's lights were when the switch turned them off, to put back: the
    /// controller keeps nothing of a light that is off.
    /// ponytail: gone when the app quits, as on the maker's page; the lights then come back as
    /// a new `Light()`. Keep it in the defaults if that is ever missed.
    private static var before: [Int?: [Int: Light]] = [:]

    /// The colors a light shows on the picture. Effects are not played: a light that changes
    /// its color shows all of its colors along itself.
    private func glow(_ light: Light?) -> [Color] {
        guard let light, light.effect != 0xf0, light.brightness > 0 else { return [Theme.raised] }
        let bright = 0.4 + (0.6 * Double(light.brightness) / 100)
        let rainbow: [Color] = [.red, .yellow, .green, .cyan, .blue, .purple]
        switch light.effect {
        case 2, 3,
            5 where light.random:
            return rainbow.map { $0.opacity(bright) }
        case 6:
            // The battery mode's own colors: green above 80%, blue above 20%, red under that.
            let charge = link.settings.battery ?? 100
            return [(charge > 80 ? Color.green : charge > 20 ? .blue : .red).opacity(bright)]
        default:
            return [Self.color(light).opacity(bright)]
        }
    }

    private static func color(_ light: Light) -> Color {
        Color(red: Double(light.red) / 255, green: Double(light.green) / 255, blue: Double(light.blue) / 255)
    }

    /// Changes the light being set, here at once and in the controller: right away, or with
    /// `paused` once the changes stop coming.
    private func set(paused: Bool = false, _ change: (inout Light) -> Void) {
        var light = link.settings.lights[max(zone, 1)] ?? Light()
        if light.effect == 0xf0 {
            // Switched off by the maker's page, which leaves nothing of what it was: start anew.
            light = Light()
        }
        change(&light)
        for one in zone == 0 ? [1, 2, 3] : [zone] {
            link.settings.lights[one] = light
        }
        link.settings.lightZone = zone
        sending?.cancel()
        let zone = zone
        sending = Task {
            // ponytail: an answer to an earlier change can put an older color back for a moment
            // while the picking goes on, and a color picked for one light is dropped if another
            // light is changed within the pause. Hold the answers back and keep a change per
            // light if either is ever seen.
            if paused {
                try? await Task.sleep(for: .milliseconds(400))
            }
            if !Task.isCancelled {
                link.write([ControllerSettings.setLight(zone: zone, light)])
            }
        }
    }

    private func option<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).font(.body).foregroundStyle(.secondary)
            content()
        }
    }

    var body: some View {
        let light = link.settings.lights[max(zone, 1)] ?? Light()
        let on = link.settings.lights.values.contains { $0.effect != 0xf0 }
        Page(title: "Lighting") {
            if link.loaded {
                Toggle(
                    on ? "On" : "Off",
                    isOn: Binding(
                        get: { on },
                        set: { turnOn in
                            sending?.cancel()
                            let profile = link.settings.profile
                            if !turnOn {
                                Self.before[profile] = link.settings.lights
                            }
                            // Written the way the lights were last set, as one or one by one
                            // with the last of them last: the controller keeps which.
                            let last = link.settings.lightZone ?? 0
                            var changes: [[UInt8]] = []
                            for one in last == 0 ? [0] : [1, 2, 3].filter({ $0 != last }) + [last] {
                                let light =
                                    turnOn
                                    ? Self.before[profile]?[max(one, 1)] ?? Light()
                                    : Light(effect: 0xf0, brightness: 0, red: 0, green: 0, blue: 0, speed: 0x5a)
                                for each in one == 0 ? [1, 2, 3] : [one] {
                                    link.settings.lights[each] = light
                                }
                                changes.append(ControllerSettings.setLight(zone: one, light))
                            }
                            link.write(changes)
                        })
                )
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .font(.body.weight(.medium))
                .accessibilityLabel("Lights")
            }
        } content: {
            if !link.loaded {
                Waiting(receiver: link.deviceName != nil)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Tabs(names: ["All"] + ControllerSettings.zoneNames, selection: $zone)
                        Spacer()
                        Button("Reset") {
                            // Every profile ships with its own look, set as one.
                            guard let profile = link.settings.profile,
                                ControllerSettings.factoryLights.indices.contains(profile)
                            else { return }
                            sending?.cancel()
                            let light = ControllerSettings.factoryLights[profile]
                            for one in 1...3 {
                                link.settings.lights[one] = light
                            }
                            link.settings.lightZone = 0
                            link.write([ControllerSettings.setLight(zone: 0, light)])
                        }
                        .buttonStyle(PanelButton(small: true))
                        .help("Puts the lights back to what this profile ships with")
                        .accessibilityLabel("Reset the lights")
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Card(title: "Effect") {
                            // One light alone takes only the first four, as on the maker's page.
                            ForEach(ControllerSettings.effects.prefix(zone == 0 ? 7 : 4), id: \.code) { effect in
                                Button {
                                    set { $0.effect = effect.code }
                                } label: {
                                    Text(effect.name).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(PanelButton(lit: light.effect == effect.code))
                                .accessibilityAddTraits(light.effect == effect.code ? .isSelected : [])
                            }
                        }
                        .frame(width: Theme.sideWidth)
                        .disabled(!on)
                        .opacity(on ? 1 : 0.4)
                        ControllerPicture(
                            lights: (1...3).map { glow(link.settings.lights[$0]) }, turns: false,
                            rearButtons: link.settings.rearButtons
                        )
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                        Card(title: zone == 0 ? "All lights" : ControllerSettings.zoneNames[zone - 1]) {
                            look(light)
                        }
                        .frame(width: Theme.sideWidth)
                        .disabled(!on)
                        .opacity(on ? 1 : 0.4)
                    }
                }
            }
        }
        // The controller remembers whether its lights were last set as one or one by one.
        .onChange(of: link.settings.lightZone, initial: true) {
            zone = link.settings.lightZone ?? zone
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            link.refresh()
        }
    }

    /// The seven colors the maker's page offers, then the system's panel for any other.
    private func colors(_ light: Light) -> some View {
        HStack(spacing: 8) {
            let swatches = [
                ("Red", [255, 0, 0]), ("Orange", [255, 128, 0]), ("Yellow", [255, 255, 0]), ("Green", [0, 255, 0]),
                ("Cyan", [0, 255, 255]), ("Blue", [0, 0, 255]), ("Magenta", [255, 0, 255]),
            ]
            ForEach(swatches, id: \.0) { name, parts in
                let chosen = parts == [light.red, light.green, light.blue]
                Button {
                    set { ($0.red, $0.green, $0.blue) = (parts[0], parts[1], parts[2]) }
                } label: {
                    Circle().fill(Self.color(Light(red: parts[0], green: parts[1], blue: parts[2])))
                        .frame(width: 26, height: 26)
                        .overlay { Circle().strokeBorder(.white, lineWidth: chosen ? 2 : 0) }
                }
                .buttonStyle(.plain)
                .modifier(Lifted())
                .accessibilityLabel(name)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
            Spacer()
            ColorPicker(
                "Any color",
                selection: Binding(
                    get: { Self.color(light) },
                    set: { picked in
                        guard let parts = NSColor(picked).usingColorSpace(.sRGB) else { return }
                        set(paused: true) {
                            $0.red = Int((parts.redComponent * 255).rounded())
                            $0.green = Int((parts.greenComponent * 255).rounded())
                            $0.blue = Int((parts.blueComponent * 255).rounded())
                        }
                    }), supportsOpacity: false
            )
            .labelsHidden()
            .help("Any color")
        }
    }

    /// What can be set for the light's effect: each effect has its own few.
    @ViewBuilder private func look(_ light: Light) -> some View {
        if light.effect == 5 {
            option("Color") {
                Tabs(
                    names: ["Single", "Random"],
                    selection: Binding(
                        get: { light.random ? 1 : 0 }, set: { random in set { $0.random = random == 1 } }))
            }
        }
        if [0, 1, 4].contains(light.effect) || (light.effect == 5 && !light.random) {
            option(light.effect == 5 ? "Single color" : "Color") { colors(light) }
        }
        option("Brightness") {
            Tabs(
                names: ["Off", "25%", "50%", "75%", "100%"],
                selection: Binding(
                    get: { Int((Double(light.brightness) / 25).rounded()) },
                    set: { step in set { $0.brightness = step * 25 } }))
        }
        if light.effect == 3 {
            option("Speed") {
                Tabs(
                    names: ControllerSettings.speeds.map(\.name),
                    selection: Binding(
                        get: { ControllerSettings.speeds.firstIndex { $0.code == light.speed } ?? 1 },
                        set: { speed in set { $0.speed = ControllerSettings.speeds[speed].code } }))
            }
        }
        if [3, 5].contains(light.effect) {
            option("Direction") {
                Tabs(
                    names: ["Forward", "Backward"],
                    selection: Binding(
                        get: { light.reversed ? 1 : 0 }, set: { way in set { $0.reversed = way == 1 } }))
            }
        }
    }
}
