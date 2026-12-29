// The app's own look. Surfaces are told apart by how light they are, not by outlines: the higher
// a surface sits, the lighter it is. One accent, the color of the controller's own light strips.

import SwiftUI

enum Theme {
    /// What is sunk in: the sidebar, the track of a choice, the buttons on the controller's picture.
    static let well = Color(red: 0.043, green: 0.043, blue: 0.059)
    static let background = Color(red: 0.071, green: 0.071, blue: 0.09)
    static let panel = Color(red: 0.11, green: 0.11, blue: 0.137)
    static let raised = Color(red: 0.165, green: 0.165, blue: 0.204)
    static let line = Color.white.opacity(0.1)
    /// A calm violet: the full brightness of the strips tires the eyes on a dark page.
    static let accent = Color(red: 0.6, green: 0.49, blue: 0.86)
    /// What is well or done: a charged battery, a finished step.
    static let good = Color(red: 0.42, green: 0.78, blue: 0.5)
    /// How wide the cards on the left and on the right of the controller's picture are.
    static let sideWidth = 350.0
}

/// A page of the app: its title over its content. It is not wider or taller than reads well and
/// sits in the middle of the window, so the title and the content are in the same place on
/// every page.
struct Page<Accessory: View, Content: View>: View {
    let title: String
    /// What stands on the title's line, right after it.
    let accessory: Accessory
    let content: Content

    init(title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        GeometryReader { window in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        Text(title).font(.title.weight(.semibold)).fontWidth(.expanded)
                        accessory
                    }
                    content.frame(maxWidth: .infinity, maxHeight: 880, alignment: .topLeading)
                }
                .frame(maxWidth: 1360)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
                .frame(minHeight: max(window.size.height, 660))
            }
        }
    }
}

extension Page where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

/// Stands in the middle of a pane in place of its settings while there is no controller to
/// read them from. `receiver` says whether at least the receiver or the cable is plugged in.
struct Waiting: View {
    let receiver: Bool
    /// macOS is replacing the driver: the controller is back as soon as that is done.
    var updating = false

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "gamecontroller").font(.system(size: 48)).foregroundStyle(.tertiary)
            Text(updating ? "Updating the driver" : receiver ? "Waiting for the controller" : "Connect the controller")
                .font(.title2.weight(.semibold))
                .padding(.top, 6)
            Text(
                updating
                    ? "macOS is putting in the new version of the driver.\nThe controller is back in a moment."
                    : receiver
                        ? "Press a button on the controller if it fell asleep, or turn it on with its switch "
                            + "at 2.4 GHz.\nIts settings show up as soon as it answers."
                        : "Plug in its 2.4 GHz receiver, or connect it with a cable and switch it to wired mode.\n"
                            + "Its settings are read and changed through either."
            )
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A titled panel. With `fill` it takes all the height it is given, so that the panels of a row
/// end on one line.
struct Card<Content: View>: View {
    let title: String
    var fill = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(.secondary)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Lifts a button while the pointer is over it: a shadow under it, a little more light on it,
/// and the hand for a pointer. Every `PanelButton` has it; a plain button asks for it itself.
struct Lifted: ViewModifier {
    /// True for a control with no surface of its own, such as a checkbox: light and shadow do not
    /// show on bare text, so a plate appears under it instead, without moving what is around.
    var plate = false
    @Environment(\.isEnabled) private var enabled
    @State private var pointed = false

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, plate ? 6 : 0)
            .padding(.vertical, plate ? 4 : 0)
            .background(
                Theme.raised.opacity(plate && pointed && enabled ? 1 : 0),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .padding(.horizontal, plate ? -6 : 0)
            .padding(.vertical, plate ? -4 : 0)
            .brightness(pointed && enabled ? 0.08 : 0)
            .shadow(color: .black.opacity(pointed && enabled ? 0.6 : 0), radius: 6, y: 3)
            .pointerStyle(enabled ? .link : .default)
            .onHover { pointed = $0 }
    }
}

/// A flat button in the app's colors; `lit` marks the chosen one of several, or the main action.
struct PanelButton: ButtonStyle {
    var lit = false
    /// True for a button that sits beside a card's title and must not outweigh it.
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font((small ? Font.subheadline : .body).weight(.medium))
            .padding(.horizontal, small ? 10 : 14)
            .padding(.vertical, small ? 4 : 8)
            .background(
                lit ? Theme.accent.opacity(configuration.isPressed ? 0.45 : 0.3) : Theme.raised,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(lit ? Theme.accent : .white.opacity(configuration.isPressed ? 0.3 : 0))
            }
            .contentShape(Rectangle())
            .modifier(Lifted())
    }
}

/// A row of choices in a sunk track; the chosen one is a raised piece that slides to its place.
struct Tabs: View {
    let names: [String]
    @Binding var selection: Int
    @Namespace private var track

    var body: some View {
        HStack(spacing: 2) {
            ForEach(names.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    Text(names[index])
                        .font(.body.weight(.medium))
                        .foregroundStyle(selection == index ? .primary : .secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background {
                            if selection == index {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Theme.raised)
                                    .matchedGeometryEffect(id: "chosen", in: track)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(Lifted())
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(.snappy(duration: 0.2), value: selection)
    }
}

/// A button that shows the chosen one of several and drops down the list of them, in `columns`
/// columns.
struct Dropdown: View {
    /// What the button says: the chosen one's name.
    let title: String
    let names: [String]
    let chosen: Int?
    var columns = 1
    /// How wide a choice of `names` is.
    var width = 130.0
    /// A picture of the choice of `names` with this index, shown over its name.
    var art: ((Int) -> AnyView)?
    /// More choices, of another kind than `names`: they stand under a line of their own, each
    /// as wide as the list, and their indices go on where those of `names` end.
    var more: [String] = []
    /// What the choices in `more` are for, said above them.
    var note = ""
    let choose: (Int) -> Void
    @State private var open = false

    private func choice(_ index: Int, _ name: String) -> some View {
        Button {
            choose(index)
            open = false
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if index < names.count {
                    art?(index)
                }
                Text(name).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(PanelButton(lit: index == chosen))
        .accessibilityAddTraits(index == chosen ? .isSelected : [])
    }

    var body: some View {
        Button {
            open = true
        } label: {
            HStack {
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(PanelButton(lit: open))
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: 8), count: columns), spacing: 8) {
                    ForEach(names.indices, id: \.self) { choice($0, names[$0]) }
                }
                if !more.isEmpty {
                    Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 4)
                    Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ForEach(more.indices, id: \.self) { choice(names.count + $0, more[$0]) }
                }
            }
            .frame(width: (Double(columns) * (width + 8)) - 8)
            .padding(12)
            .background(Theme.background)
            .environment(\.colorScheme, .dark)
        }
    }
}

/// A slider from 0 to 100% in the app's colors. It keeps the value inside `range` and calls
/// `done` when the drag ends.
struct LevelSlider: View {
    let name: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let done: () -> Void
    /// True while the pointer is over the track: the knob then has a glow around it.
    @State private var pointed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.body).foregroundStyle(.secondary)
                Spacer()
                Text("\(value)%").font(.body.weight(.semibold)).monospacedDigit()
            }
            GeometryReader { geometry in
                // The knob's middle goes from half a knob inside one end of the track to half a
                // knob inside the other, so that at 0 and at 100% the whole knob is still over
                // the track: the half of it past the end took no clicks.
                let travel = geometry.size.width - 16
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.raised).frame(height: 6)
                    Capsule().fill(Theme.accent).frame(width: 8 + (travel * Double(value) / 100), height: 6)
                    Circle().fill(.white).frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                        .background {
                            Circle().fill(Theme.accent.opacity(pointed ? 0.35 : 0)).frame(width: 28, height: 28)
                        }
                        .offset(x: travel * Double(value) / 100)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { pointed = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let asked = Int(((drag.location.x - 8) / travel * 100).rounded())
                            value = min(max(asked, range.lowerBound), range.upperBound)
                        }
                        .onEnded { _ in done() })
            }
            .frame(height: 20)
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(value) percent")
        .accessibilityAdjustableAction { direction in
            value = min(max(value + (direction == .increment ? 1 : -1), range.lowerBound), range.upperBound)
            done()
        }
    }
}
