// What ties a card of the Controller pane to the part of the controller it sets while the
// pointer is over the card: an outline around the card, and a line from it to that part on the
// picture.

import SwiftUI

/// Where things are on the page, by name: each card under its title, and the controller's
/// picture as "picture".
struct Places: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Outlines a card while the pointer is over it and tells the page where the card is.
struct Tied: ViewModifier {
    let title: String
    @Binding var pointed: String?

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(pointed == title ? 0.45 : 0), lineWidth: 1.5)
            }
            .anchorPreference(key: Places.self, value: .bounds) { [title: $0] }
            .onHover { inside in
                if inside {
                    pointed = title
                } else if pointed == title {
                    pointed = nil
                }
            }
    }
}

/// The lines from a card to parts of the picture, drawn as the leaders of an engineering
/// drawing are: a straight line at a slant from a dot next to the card to a dot on the part,
/// never along the cards. A line that points at several parts forks on its way, a branch to
/// each.
struct TieLines: View {
    /// The middles of the parts a card can point at, on the picture's 440 x 320 sheet, as
    /// ControllerPicture draws them: the rear buttons M1...M6, the sticks, the triggers as the
    /// top view shows them, and the motors in the controller's order.
    static let rear = [(322.4, 188.1), (117.6, 188.1), (329.4, 237.8), (110.6, 237.8), (169.3, 77.5), (270.7, 77.5)]
    static let sticks = [(105.6, 106.2), (278.7, 171.8)]
    static let triggers = [(86.0, 103.0), (358, 103)]
    static let motors = [(48.0, 278.0), (392, 278), (62, 68), (378, 68)]

    let places: [String: Anchor<CGRect>]
    /// The title of the card the lines start at, nil for no lines.
    let card: String?
    /// The parts each line ends at, and how far along the card's width it starts, from 0 to 1,
    /// if it has a place of its own there: the middle of the control that sets its part.
    let lines: [(from: Double?, parts: [(Double, Double)])]
    /// The one part to draw a line to, of all in `lines`, nil for all of them. The line to it
    /// stays where it is among the others, so that it does not jump as the pointer goes from
    /// the card to the row of one part.
    let only: (Double, Double)?

    var body: some View {
        GeometryReader { proxy in
            if let card = card.flatMap({ places[$0] }), let picture = places["picture"] {
                // Half of the gap between the cards away from the card.
                let around = proxy[card].insetBy(dx: -6, dy: -6)
                // The picture's drawing is the top of it, as wide as the whole of it.
                let sheet = proxy[picture]
                Canvas { context, _ in
                    func place(_ part: (Double, Double)) -> CGPoint {
                        CGPoint(x: sheet.minX + part.0 * sheet.width / 440, y: sheet.minY + part.1 * sheet.width / 440)
                    }
                    for (from, parts) in lines {
                        let points = parts.map(place)
                        // The line aims at the middle of its parts.
                        let aim = CGPoint(
                            x: points.map(\.x).reduce(0, +) / Double(points.count),
                            y: points.map(\.y).reduce(0, +) / Double(points.count))
                        // It starts at the point next to the card that is nearest to that middle.
                        // From a card in a corner of the page that is the corner, and the line
                        // slants by itself. From a card straight above, below or beside, the
                        // start moves along the card's edge, up or away from the card's middle,
                        // until the line slants: by 30 degrees to one part, by 45 to several,
                        // so that a branch to the far part stays clear of the near one. It
                        // stops short of the card's corner, where the line would seem to come
                        // from the card next to it. A line with a place of its own starts
                        // there instead, on the card's edge that faces the picture.
                        let slant = points.count > 1 ? 1 : 0.58
                        var start = CGPoint(
                            x: min(max(aim.x, around.minX), around.maxX), y: min(max(aim.y, around.minY), around.maxY))
                        if let from {
                            start.x = around.minX + (around.width * from)
                        } else if start.x == aim.x {
                            let lean = abs(aim.y - start.y) * slant
                            start.x = min(
                                max(start.x + (start.x < around.midX ? -lean : lean), around.minX + 20),
                                around.maxX - 20)
                        } else if start.y == aim.y {
                            start.y = max(start.y - abs(aim.x - start.x) * slant, around.minY + 20)
                        }
                        // The line forks seven tenths of the way to its nearest part, measured
                        // along it, so that every branch goes on forward. To one part that is
                        // a point of the straight line.
                        let way = CGSize(width: aim.x - start.x, height: aim.y - start.y)
                        let length = max(hypot(way.width, way.height), 1)
                        let along: [CGFloat] = points.map { point in
                            let across: CGFloat = (point.x - start.x) * way.width
                            return across + ((point.y - start.y) * way.height)
                        }
                        let share: CGFloat = 0.7 * (along.min() ?? 0) / (length * length)
                        let fork = CGPoint(x: start.x + (way.width * share), y: start.y + (way.height * share))
                        var ends: [CGPoint] = []
                        for (part, point) in zip(parts, points) where (only ?? part) == part {
                            ends.append(point)
                        }
                        if ends.isEmpty {
                            continue
                        }
                        var line = Path()
                        line.move(to: start)
                        line.addLine(to: fork)
                        for point in ends {
                            line.move(to: fork)
                            line.addLine(to: point)
                        }
                        context.stroke(line, with: .color(Theme.accent), lineWidth: 1.5)
                        for dot in [start] + ends {
                            context.fill(
                                Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)),
                                with: .color(Theme.accent))
                        }
                    }
                }
                // Faint, close to the unlit part of the gauges: at full strength the lines are
                // the brightest thing on the page.
                .opacity(0.45)
            }
        }
        .allowsHitTesting(false)
    }
}
