// Device information: what the controller is doing right now and how it is set up. Read-only.
// The cards are laid out as on the controller maker's own settings page, so that the same thing
// is found in the same place: the left side's settings on the left, the right side's on the
// right, the rear buttons above and below the controller. The page fills the window's height.

import SwiftUI

/// A setting's name with its value in large type under it.
private struct Value: View {
    let name: String
    let value: String
    var unit = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.title.weight(.semibold)).monospacedDigit()
                Text(unit).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Half a dial from 0% on the left to 100% on the right, in ten parts of 10% each; the part of
/// a trigger's travel in use is lit.
struct TriggerDial: View {
    let range: ClosedRange<Int>

    var body: some View {
        Canvas { context, size in
            let thick = size.width / 11
            func arc(_ from: Double, _ end: Double) -> Path {
                Path { path in
                    path.addArc(
                        center: CGPoint(x: size.width / 2, y: size.height - 1),
                        radius: min(size.width / 2, size.height - 1) - thick / 2,
                        startAngle: .degrees(180 + from * 1.8), endAngle: .degrees(180 + end * 1.8), clockwise: false)
                }
            }
            for part in stride(from: 0.0, to: 100, by: 10) {
                // A gap between the parts: each one is drawn a little short at both ends.
                context.stroke(arc(part + 0.7, part + 9.3), with: .color(Theme.raised), lineWidth: thick)
                let from = max(part + 0.7, Double(range.lowerBound))
                let end = min(part + 9.3, Double(range.upperBound))
                if from < end {
                    context.stroke(arc(from, end), with: .color(Theme.accent), lineWidth: thick)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A stick's response curve on a grid.
struct CurveChart: View {
    let curve: StickCurve

    var body: some View {
        Canvas { context, size in
            // Movement runs to the right, response up, both 0 to 100%. The margins hold the
            // axes' names and the numbers under the movement axis.
            let plot = CGRect(x: 16, y: 2, width: size.width - 28, height: size.height - 30)
            func place(_ point: (x: Int, y: Int)) -> CGPoint {
                CGPoint(
                    x: plot.minX + Double(point.x) / 100 * plot.width,
                    y: plot.maxY - Double(point.y) / 100 * plot.height)
            }
            func label(_ text: String) -> Text {
                Text(text).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            // A strong grid line every 20%, a faint one every 5%.
            var grid = Path()
            var fine = Path()
            for step in stride(from: 0, through: 100, by: 5) {
                if step % 20 == 0 {
                    grid.move(to: place((step, 0)))
                    grid.addLine(to: place((step, 100)))
                    grid.move(to: place((0, step)))
                    grid.addLine(to: place((100, step)))
                    context.draw(label("\(step)"), at: CGPoint(x: place((step, 0)).x, y: plot.maxY + 3), anchor: .top)
                } else {
                    fine.move(to: place((step, 0)))
                    fine.addLine(to: place((step, 100)))
                    fine.move(to: place((0, step)))
                    fine.addLine(to: place((100, step)))
                }
            }
            context.stroke(fine, with: .color(Theme.line.opacity(0.3)), lineWidth: 1)
            context.stroke(grid, with: .color(Theme.line), lineWidth: 1)
            context.draw(label("Movement (%)"), at: CGPoint(x: plot.maxX, y: size.height), anchor: .bottomTrailing)
            var turned = context
            turned.translateBy(x: 5, y: plot.midY)
            turned.rotate(by: .degrees(-90))
            turned.draw(label("Response (%)"), at: .zero)
            var line = Path()
            line.move(to: place((0, 0)))
            for point in [(x: curve.deadZone, y: 0)] + curve.points + [(x: curve.outerThreshold, y: 100)] {
                line.addLine(to: place(point))
            }
            // What is under the curve is tinted, so that its shape reads at a glance.
            var under = line
            under.addLine(to: place((100, 100)))
            under.addLine(to: place((100, 0)))
            under.closeSubpath()
            context.fill(under, with: .color(Theme.accent.opacity(0.1)))
            context.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            for point in curve.points {
                let dot = place(point)
                context.fill(
                    Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)),
                    with: .color(.white))
            }
        }
        .accessibilityHidden(true)
    }
}

struct OverviewView: View {
    let link: ControllerLink
    /// The rear button the pointer is over in the cards, M1...M6.
    @State private var pointed: Int?

    // One side's cards: 0 is the left, 1 the right.

    private func trigger(_ side: Int) -> some View {
        let range = link.settings.triggers[side]
        return Card(title: side == 0 ? "Left trigger" : "Right trigger", fill: true) {
            HStack(spacing: 14) {
                // The dial with its two ends named under it.
                VStack(spacing: 2) {
                    TriggerDial(range: range).frame(height: 58)
                    HStack {
                        Text("0%")
                        Spacer()
                        Text("100%")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                .frame(width: 108)
                Value(name: "Start", value: "\(range.lowerBound)", unit: "%")
                Value(name: "End", value: "\(range.upperBound)", unit: "%")
            }
        }
        .frame(width: Theme.sideWidth)
    }

    @ViewBuilder private func stick(_ side: Int) -> some View {
        if let slot = link.settings.selectedCurve[side], let curve = link.settings.curves[side][slot] {
            Card(title: side == 0 ? "Left stick" : "Right stick", fill: true) {
                HStack {
                    Value(name: "Dead Zone", value: "\(curve.deadZone)", unit: "%")
                    Value(name: "Outer Threshold", value: "\(curve.outerThreshold)", unit: "%")
                }
                HStack {
                    let invert = (curve.invertX ? "X" : "") + (curve.invertY ? "Y" : "")
                    Value(name: "Invert", value: invert.isEmpty ? "None" : invert)
                    Value(name: "Response Curve", value: ControllerSettings.curveNames[slot])
                }
                // The chart takes the height that is left, as far as it stays about square.
                CurveChart(curve: curve)
                    .aspectRatio(1.05, contentMode: .fit)
                    .frame(minHeight: 185, maxHeight: .infinity)
            }
            .frame(width: Theme.sideWidth)
        } else {
            // Keeps the picture in the middle while a stick's curve is not read yet.
            Color.clear.frame(width: Theme.sideWidth)
        }
    }

    private func vibration(_ side: Int) -> some View {
        Card(title: side == 0 ? "Left vibration" : "Right vibration", fill: true) {
            HStack(spacing: 12) {
                Image(systemName: "dot.radiowaves.left.and.right").font(.title).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                // The motors answer in the order bottom left, bottom right, top left, top right.
                Value(name: "Top", value: "\(link.settings.vibration[side + 2])", unit: "%")
                Value(name: "Bottom", value: "\(link.settings.vibration[side])", unit: "%")
            }
        }
        .frame(width: Theme.sideWidth)
    }

    /// What some of the rear buttons act as. The one under the pointer is marked on the picture,
    /// which turns to the side it is on.
    private func rear(_ title: String, _ buttons: [Int]) -> some View {
        Card(title: title, fill: true) {
            HStack {
                ForEach(buttons, id: \.self) { button in
                    Value(
                        name: "\(ControllerSettings.rearNames[button - 1]) (M\(button))",
                        value: link.settings.rearButtons[button].map(ControllerSettings.buttonName) ?? "-"
                    )
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside {
                            pointed = button
                        } else if pointed == button {
                            pointed = nil
                        }
                    }
                }
            }
        }
    }

    var body: some View {
        Page(title: "Device Information") {
            // Three rows of three. The cards of the first and the last row are as tall as the
            // tallest of their row; the middle row, with the picture and the sticks' charts,
            // takes the height that is left.
            VStack(spacing: 12) {
                if link.loaded {
                    HStack(spacing: 12) {
                        trigger(0)
                        rear("Front buttons", [5, 6])
                        trigger(1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    if link.loaded {
                        stick(0)
                    }
                    ControllerPicture(marked: pointed, rearButtons: link.settings.rearButtons)
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if link.loaded {
                        stick(1)
                    }
                }
                if link.loaded {
                    HStack(spacing: 12) {
                        vibration(0)
                        rear("Back paddles", [2, 4, 1, 3])
                        vibration(1)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(
                        link.deviceName == nil
                            ? "Plug in the 2.4 GHz receiver: settings are read through it"
                            : "Waiting for the controller to answer"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            link.refresh()
        }
    }
}
