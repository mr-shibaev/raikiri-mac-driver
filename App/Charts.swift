// What the Controller pane's cards draw: the dial of a trigger's travel, a stick's travel seen
// from above and a stick's response curve.

import GameController
import SwiftUI

/// Half a dial from 0% on the left to 100% on the right, in ten parts of 10% each; the part of
/// a trigger's travel in use is lit, and where it starts and ends is written under the dial.
/// The dial also fills up as far as the trigger is pressed.
struct RangeDial: View {
    let range: ClosedRange<Int>
    /// How far the trigger is from its rest, 0...1. The gamepad is nil while the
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

/// A stick's travel seen from above, since a stick moves all the way round and half a dial
/// shows only how far: the ring from the dead zone to the outer threshold is lit, and a dot
/// stands where the controller reports the stick to be.
struct StickDial: View {
    let side: Int
    let deadZone: Int
    let outerThreshold: Int

    var body: some View {
        _ = LiveInput.shared.changes
        let pad = GCController.controllers().first?.extendedGamepad
        let stick = side == 0 ? pad?.leftThumbstick : pad?.rightThumbstick
        let across = Double(stick?.xAxis.value ?? 0)
        let up = Double(stick?.yAxis.value ?? 0)
        return Canvas { context, size in
            // The dot's own size is left free at the edge, so that it stays whole at full travel.
            let reach = (min(size.width, size.height) / 2) - 4
            func disc(_ right: Double, _ down: Double, _ radius: Double) -> Path {
                Path(
                    ellipseIn: CGRect(
                        x: (size.width / 2) + right - radius, y: (size.height / 2) + down - radius,
                        width: radius * 2, height: radius * 2))
            }
            context.fill(disc(0, 0, reach), with: .color(Theme.raised))
            // The edge of the whole travel is drawn, since what lies past a small outer
            // threshold is close to the card's own color.
            context.stroke(disc(0, 0, reach), with: .color(Theme.accent.opacity(0.45)), lineWidth: 1.5)
            var used = disc(0, 0, reach * Double(outerThreshold) / 100)
            used.addPath(disc(0, 0, reach * Double(min(deadZone, outerThreshold)) / 100))
            context.fill(used, with: .color(Theme.accent.opacity(0.35)), style: FillStyle(eoFill: true))
            // ponytail: the dot is what the controller reports, after its dead zone and curve,
            // so it leaves the middle only past the dead zone's ring. The stick's raw position
            // is not in the reports the driver gets.
            // A corner of both axes at once is further than 1 from the middle: kept on the edge.
            let far = max(1, hypot(across, up))
            // Small, so that a dead zone of a tenth of the travel still shows round it at rest.
            context.fill(disc(across / far * reach, -up / far * reach, 3), with: .color(.white))
        }
        .accessibilityHidden(true)
    }
}

/// A stick's response curve on a grid. Its points can be dragged if `change` is given: the
/// four in the middle both ways, the two ends, the dead zone and the outer threshold, along
/// the movement only.
struct CurveChart: View {
    let curve: StickCurve
    /// Takes the curve with a point moved, while that point is dragged.
    var change: ((StickCurve) -> Void)?
    /// Called when a drag ends.
    var done: () -> Void = {}
    /// The point under the pointer, and the one being dragged.
    @State private var near: Int?
    @State private var held: Int?

    var body: some View {
        // ponytail: the points move by the pointer only; give them keys to move by if somebody
        // needs to set a curve without a mouse.
        GeometryReader { proxy in
            // Movement runs to the right, response up, both 0 to 100%. The margins hold the
            // axes' names and the numbers under the movement axis.
            let plot = CGRect(x: 16, y: 2, width: proxy.size.width - 28, height: proxy.size.height - 30)
            func place(_ point: (x: Int, y: Int)) -> CGPoint {
                CGPoint(
                    x: plot.minX + Double(point.x) / 100 * plot.width,
                    y: plot.maxY - Double(point.y) / 100 * plot.height)
            }
            // The curve runs from the end of the dead zone to the outer threshold.
            let ends = [(x: curve.deadZone, y: 0)] + curve.points + [(x: curve.outerThreshold, y: 100)]
            // The point within reach of the pointer, on a chart whose points can be moved.
            func reached(_ spot: CGPoint) -> Int? {
                let far = ends.map { hypot(place($0).x - spot.x, place($0).y - spot.y) }
                return far.indices.min { far[$0] < far[$1] }.flatMap { change != nil && far[$0] <= 12 ? $0 : nil }
            }
            return Canvas { context, size in
                func label(_ text: String) -> Text {
                    Text(text).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                // A strong grid line every 20%. The faint ones split a cell of that grid into four
                // across the movement and three up the response, as Gear Link's chart does.
                var grid = Path()
                var fine = Path()
                for step in 0...20 {
                    let across = plot.minX + (Double(step) * plot.width / 20)
                    var line = Path()
                    line.move(to: CGPoint(x: across, y: plot.minY))
                    line.addLine(to: CGPoint(x: across, y: plot.maxY))
                    if step % 4 == 0 {
                        grid.addPath(line)
                        context.draw(label("\(step * 5)"), at: CGPoint(x: across, y: plot.maxY + 3), anchor: .top)
                    } else {
                        fine.addPath(line)
                    }
                }
                for step in 0...15 {
                    let down = plot.maxY - (Double(step) * plot.height / 15)
                    var line = Path()
                    line.move(to: CGPoint(x: plot.minX, y: down))
                    line.addLine(to: CGPoint(x: plot.maxX, y: down))
                    if step % 3 == 0 {
                        grid.addPath(line)
                    } else {
                        fine.addPath(line)
                    }
                }
                context.stroke(fine, with: .color(Theme.line.opacity(0.3)), lineWidth: 1)
                context.stroke(grid, with: .color(Theme.line), lineWidth: 1)
                context.draw(label("Movement (%)"), at: CGPoint(x: plot.maxX, y: size.height), anchor: .bottomTrailing)
                var turned = context
                turned.translateBy(x: 5, y: plot.midY)
                turned.rotate(by: .degrees(-90))
                turned.draw(label("Response (%)"), at: .zero)
                // Drawn smooth through its points, as Gear Link draws it. What the controller
                // gives between two points is not known to be this bend: the one value measured
                // there fits a straight line as well.
                let spots = ends.map(place)
                var line = Path()
                line.move(to: spots[0])
                for index in 1..<spots.count {
                    let from = spots[index - 1]
                    let to = spots[index]
                    let before = spots[max(index - 2, 0)]
                    let after = spots[min(index + 1, spots.count - 1)]
                    // Kept within the two points both ways, so that the bend never turns back.
                    func within(_ across: Double, _ down: Double) -> CGPoint {
                        CGPoint(x: min(max(across, from.x), to.x), y: min(max(down, to.y), from.y))
                    }
                    line.addCurve(
                        to: to,
                        control1: within(from.x + ((to.x - before.x) / 6), from.y + ((to.y - before.y) / 6)),
                        control2: within(to.x - ((after.x - from.x) / 6), to.y - ((after.y - from.y) / 6)))
                }
                // What is under the curve is tinted, so that its shape reads at a glance.
                var under = line
                under.addLine(to: place((100, 100)))
                under.addLine(to: place((100, 0)))
                under.closeSubpath()
                context.fill(under, with: .color(Theme.accent.opacity(0.1)))
                context.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                // The point under the pointer, or being dragged, has a ring round it, so that it
                // shows from under the pointer.
                for (index, dot) in spots.enumerated() {
                    if index == (held ?? near) {
                        context.fill(
                            Path(ellipseIn: CGRect(x: dot.x - 12, y: dot.y - 12, width: 24, height: 24)),
                            with: .color(Theme.accent.opacity(0.35)))
                    }
                    context.fill(
                        Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)),
                        with: .color(.white))
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard let index = held ?? reached(drag.startLocation) else { return }
                        held = index
                        // A point stays between its neighbors both ways: the curve has to keep
                        // rising. The two ends stay at no response and at all of it.
                        let across = Int(((drag.location.x - plot.minX) / plot.width * 100).rounded())
                        let up = Int(((plot.maxY - drag.location.y) / plot.height * 100).rounded())
                        let last = ends.count - 1
                        let asked = min(
                            max(across, index == 0 ? 0 : ends[index - 1].x + 1),
                            index == last ? 100 : ends[index + 1].x - 1)
                        var moved = curve
                        if index == 0 {
                            moved.deadZone = asked
                        } else if index == last {
                            moved.outerThreshold = asked
                        } else {
                            moved.points[index - 1] = (
                                x: asked, y: min(max(up, ends[index - 1].y + 1), ends[index + 1].y - 1)
                            )
                        }
                        change?(moved)
                    }
                    .onEnded { _ in
                        if held != nil {
                            done()
                        }
                        held = nil
                    },
                isEnabled: change != nil
            )
            .onContinuousHover { phase in
                if case .active(let spot) = phase {
                    near = reached(spot)
                } else {
                    near = nil
                }
            }
            // An open hand over a point, a closed one while it is dragged.
            .pointerStyle(held != nil ? .grabActive : near != nil ? .grabIdle : nil)
        }
        .accessibilityHidden(true)
    }
}
