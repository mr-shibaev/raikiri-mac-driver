// What the Controller pane's cards draw: the dial of a trigger's or a stick's travel and a
// stick's response curve.

import GameController
import SwiftUI

/// Half a dial from 0% on the left to 100% on the right, in ten parts of 10% each; the part of
/// a trigger's or a stick's travel in use is lit, and where it starts and ends is written under
/// the dial. The dial also fills up as far as the trigger is pressed or the stick is moved.
struct RangeDial: View {
    let range: ClosedRange<Int>
    /// How far the trigger or the stick is from its rest, 0...1. The gamepad is nil while the
    /// driver's controller is not there.
    let live: (GCExtendedGamepad?) -> Float
    /// The color of the range and of what fills the dial.
    var color = Theme.accent

    var body: some View {
        VStack(spacing: 2) {
            dial
            // The set start and end, under the two ends of the arc.
            HStack {
                Text("\(range.lowerBound)%")
                Spacer()
                Text("\(range.upperBound)%")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }

    private var dial: some View {
        // What the controller reports, 0...100: nothing up to the range's start, everything from
        // its end on.
        _ = LiveInput.shared.changes
        let pressed = Double(live(GCController.controllers().first?.extendedGamepad)) * 100
        return Canvas { context, size in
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
                    // The range is faint, so that what fills the dial stands out.
                    context.stroke(arc(from, end), with: .color(color.opacity(0.35)), lineWidth: thick)
                }
                if part + 0.7 < pressed {
                    context.stroke(
                        arc(part + 0.7, min(part + 9.3, pressed)), with: .color(color), lineWidth: thick)
                }
            }
        }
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
