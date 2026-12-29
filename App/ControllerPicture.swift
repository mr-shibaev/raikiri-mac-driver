// A drawing of the controller that lights up what is pressed, as GameController (and so the
// driver) reports it. The outline (ControllerOutline.swift) and the places of the parts are traced
// from photos of the real controller; the drawing itself is this project's own: flat shapes, with
// the depth made by lighter and darker tones instead of outlines.

import GameController
import SwiftUI

// Shapes on the picture's 440 x 320 sheet.

private func at(_ across: Double, _ down: Double) -> CGPoint { CGPoint(x: across, y: down) }

/// A shade of the shell's gray: 0 is black.
private func tone(_ light: Double) -> Color { Color(red: light, green: light, blue: light * 1.2) }

private func oval(_ midX: Double, _ midY: Double, _ width: Double, _ height: Double) -> Path {
    Path(ellipseIn: CGRect(x: midX - width / 2, y: midY - height / 2, width: width, height: height))
}

private func circle(_ midX: Double, _ midY: Double, _ radius: Double) -> Path {
    oval(midX, midY, radius * 2, radius * 2)
}

private func box(_ left: Double, _ top: Double, _ width: Double, _ height: Double, _ radius: Double = 5) -> Path {
    Path(roundedRect: CGRect(x: left, y: top, width: width, height: height), cornerRadius: radius)
}

/// The small buttons in the middle and the paddles on the back lean.
private func leaning(
    _ midX: Double, _ midY: Double, _ angle: Double, _ width: Double = 22, _ height: Double = 17
) -> Path {
    Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: 5)
        .applying(CGAffineTransform(translationX: midX, y: midY).rotated(by: angle))
}

/// A shape through the corners; `soft` rounds them off by that much.
private func area(_ corners: [(Double, Double)], soft: Double = 0) -> Path {
    var path = Path()
    path.addLines(corners.map { at($0.0, $0.1) })
    path.closeSubpath()
    return soft == 0 ? path : path.union(path.strokedPath(StrokeStyle(lineWidth: soft * 2, lineJoin: .round)))
}

/// The same shape on the other half of the sheet.
private func mirrored(_ shape: Path) -> Path {
    shape.applying(CGAffineTransform(translationX: 440, y: 0).scaledBy(x: -1, y: 1))
}

struct ControllerPicture: View {
    /// A rear button to mark, M1...M6: the picture turns to the side that button is on.
    var marked: Int?
    /// Rear buttons to outline: the ones a card under the pointer sets.
    var outlined: [Int] = []
    /// True to show the four vibration motors on the front.
    var motors = false
    /// The motor to mark, in the controller's order: bottom left, bottom right, top left, top right.
    var motor: Int?
    /// The stick to mark on the front: 0 is the left one, 1 the right.
    var markedStick: Int?
    /// The trigger to mark, 0 left or 1 right: it is seen best from the top.
    var markedTrigger: Int?
    /// The colors of the left strip, the right strip and the logo's dot; several colors of one
    /// light run along it. The app's own color unless the page is about the lights.
    var lights = [[Color]](repeating: [Theme.accent], count: 3)
    /// The color of what is pressed or marked.
    var mark = Theme.accent
    /// False for a picture that stays on its front, without the choice of a view under it.
    var turns = true
    /// What the rear buttons act as, by button code. The controller reports a rear button as the
    /// button it acts as, so that is what lights it up here: it cannot be told from the real one.
    var rearButtons: [Int: UInt8] = [:]
    /// The view shown: 0 is the front, 1 the back, 2 the top.
    @State private var view = 0

    var body: some View {
        let pad = GCController.controllers().first?.extendedGamepad
        // SwiftUI redraws a canvas only when what its closure captured has changed, and the gamepad
        // object stays the same one. Capturing the count makes every input change redraw it.
        let stamp = LiveInput.shared.changes
        // The same goes for the view: held only through this struct, a change of it is missed.
        let shown = view
        VStack(spacing: 10) {
            Canvas { context, size in
                _ = stamp
                let view = shown
                // Drawn on a 440 x 320 sheet. The back is drawn as if seen through the controller:
                // what is under the left hand stays on the left, so nobody has to turn the
                // picture over in their head.
                context.scaleBy(x: size.width / 440, y: size.width / 440)
                if view == 2 {
                    // The top is less tall than the sheet. It sits in the middle of it, so that
                    // nothing under the picture moves when the view changes. It was traced with
                    // the triggers at the bottom and is shown upside down, the way the player
                    // sees it when tipping the controller's far edge up: triggers at the top,
                    // left hand on the left.
                    context.translateBy(x: 0, y: 259)
                    context.scaleBy(x: 1, y: -1)
                }
                func light(_ shape: Path, _ lit: Double, in context: GraphicsContext) {
                    if lit > 0 {
                        var glow = context
                        glow.addFilter(.shadow(color: mark.opacity(lit * 0.7), radius: 5))
                        glow.fill(shape, with: .color(mark.opacity(lit)))
                    }
                }
                // A light strip: a line with a soft glow around it.
                func strip(_ line: Path, _ width: Double, _ colors: [Color]) {
                    var rim = context
                    rim.addFilter(.shadow(color: colors[0].opacity(0.6), radius: 3))
                    let ends = line.boundingRect
                    rim.stroke(
                        line,
                        with: .linearGradient(
                            Gradient(colors: colors), startPoint: at(0, ends.minY), endPoint: at(0, ends.maxY)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }
                // A part that stands out of the shell: a dark foot and a lighter top just above it.
                func draw(_ shape: Path, lit: Double, top: Double = 0.3) {
                    context.fill(shape.offsetBy(dx: 0, dy: view == 2 ? -2 : 2), with: .color(tone(0.05)))
                    context.fill(shape, with: .color(tone(top)))
                    light(shape, lit, in: context)
                }
                func name(_ text: String, _ place: CGPoint, lit: Bool = false) {
                    // The top view is upside down, its words are not.
                    var upright = context
                    if view == 2 {
                        upright.translateBy(x: 0, y: 2 * place.y)
                        upright.scaleBy(x: 1, y: -1)
                    }
                    upright.draw(
                        Text(text).font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(lit ? Theme.accent : .white.opacity(0.6)),
                        at: place)
                }
                // M1...M6 with the hand and place it is under next to it. The marked one is lit
                // faintly, a pressed one fully.
                func rear(_ button: Int, _ shape: Path, _ place: CGPoint) {
                    let inputs: [UInt8: GCControllerButtonInput?] = [
                        0x00: pad?.dpad.up, 0x01: pad?.dpad.down, 0x02: pad?.dpad.left, 0x03: pad?.dpad.right,
                        0x04: pad?.leftThumbstickButton, 0x05: pad?.rightThumbstickButton, 0x06: pad?.leftShoulder,
                        0x07: pad?.rightShoulder, 0x08: pad?.buttonA, 0x09: pad?.buttonB, 0x0a: pad?.buttonX,
                        0x0b: pad?.buttonY, 0x0d: pad?.buttonMenu, 0x0e: pad?.buttonOptions, 0x1a: pad?.leftTrigger,
                        0x1b: pad?.rightTrigger,
                    ]
                    let pressed = rearButtons[button].flatMap { inputs[$0] }??.isPressed == true
                    draw(shape, lit: pressed ? 1 : marked == button ? 0.45 : 0)
                    context.stroke(shape, with: .color(mark.opacity(outlined.contains(button) ? 1 : 0)), lineWidth: 1.5)
                    name(
                        ["R upper", "L upper", "R lower", "L lower", "L", "R"][button - 1], place,
                        lit: marked == button || outlined.contains(button))
                }
                // A stick: a well, a ring in it, and a cap with a dish that follows the stick.
                func stick(
                    _ side: Int, _ midX: Double, _ midY: Double, _ input: GCControllerDirectionPad?,
                    _ click: GCControllerButtonInput?
                ) {
                    context.fill(circle(midX, midY, 35.5), with: .color(tone(0.05)))
                    context.fill(circle(midX, midY, 31), with: .color(tone(0.19)))
                    light(circle(midX, midY, 31), markedStick == side ? 0.7 : 0, in: context)
                    let capX = midX + Double(input?.xAxis.value ?? 0) * 8
                    let capY = midY - Double(input?.yAxis.value ?? 0) * 8
                    let pressed = click?.isPressed == true
                    draw(circle(capX, capY, 26.5), lit: pressed ? 1 : 0, top: 0.32)
                    context.fill(circle(capX, capY, 19), with: .color(tone(0.25).opacity(pressed ? 0 : 1)))
                }
                let leftTrigger = Double(pad?.leftTrigger.value ?? 0)
                let rightTrigger = Double(pad?.rightTrigger.value ?? 0)
                let leftBumper = pad?.leftShoulder.isPressed == true ? 1.0 : 0
                let rightBumper = pad?.rightShoulder.isPressed == true ? 1.0 : 0

                let columns = [ControllerOutline.front, ControllerOutline.back, ControllerOutline.top][view]
                let shell = ControllerOutline.shell(columns)
                if view == 0 {
                    // The triggers are behind the bumpers: only a low back shows over each shoulder,
                    // along its curve and darker than what is in front of it.
                    for (span, lit) in zip([94.0...153, 287...346], [leftTrigger, rightTrigger]) {
                        let shoulder = columns.filter { span.contains($0[0]) }
                        // Lower at both ends than in the middle.
                        let over = shoulder.enumerated().map {
                            ($1[0], $1[1] - ($0 % (shoulder.count - 1) == 0 ? 2 : 6))
                        }
                        draw(area(over + shoulder.reversed().map { ($0[0], $0[1] + 12) }, soft: 2), lit: lit, top: 0.12)
                    }
                }
                if view != 2 {
                    // The light strips glow along the outer edge of the grips, from the middle of
                    // the side down around the tip: the shell covers the inner half of the line.
                    for (side, colors) in zip(
                        [Array(columns.prefix(12)), Array(columns.suffix(12).reversed())], lights)
                    {
                        var line = Path()
                        line.addLines(
                            side.prefix(10).reversed().map { at($0[0], $0[1]) } + side.map { at($0[0], $0[2]) })
                        strip(line, 9, colors)
                    }
                }
                context.fill(shell, with: .color(tone(0.14)))
                // What lies on the shell's surface is cut to the shell.
                var inside = context
                inside.clip(to: shell)
                func zone(_ shape: Path, _ shade: Double, lit: Double = 0) {
                    inside.fill(shape, with: .color(tone(shade)))
                    light(shape, lit, in: inside)
                }

                if view == 2 {
                    // The numbers are the traced ones, before the picture is turned over: the face
                    // is the band at their top, under it the bumpers with the cable's socket
                    // between them, under those the triggers and the underside.
                    zone(
                        area([(30, 0), (410, 0), (400, 72), (424, 106), (424, 118), (16, 118), (16, 106), (40, 72)]),
                        0.2)
                    zone(box(113, 118, 216, 90, 0), 0.1)
                    zone(box(171, 83, 104.4, 39.5, 0), 0.17)
                    context.fill(box(208.8, 93.2, 28.7, 10.9, 5.4), with: .color(tone(0.05)))
                    for (side, lit) in [leftTrigger, rightTrigger].enumerated() {
                        draw(
                            area(ControllerOutline.topTriggers[side], soft: 2),
                            lit: max(lit, markedTrigger == side ? 0.45 : 0), top: 0.22)
                    }
                    for (corners, lit) in zip(ControllerOutline.topBumpers, [leftBumper, rightBumper]) {
                        draw(area(corners, soft: 2), lit: lit, top: 0.27)
                    }
                    name("LB", at(112, 103), lit: leftBumper > 0)
                    name("RB", at(332, 103), lit: rightBumper > 0)
                    name("LT", at(86, 158), lit: leftTrigger > 0)
                    name("RT", at(358, 158), lit: rightTrigger > 0)
                    // A stick from the side: its ring on the face, the stem, and the cap, which
                    // leans with the stick.
                    let posts: [(cap: CGPoint, input: GCControllerDirectionPad?, click: GCControllerButtonInput?)] = [
                        (at(103.6, 31.9), pad?.leftThumbstick, pad?.leftThumbstickButton),
                        (at(277.4, 14.3), pad?.rightThumbstick, pad?.rightThumbstickButton),
                    ]
                    for post in posts {
                        context.fill(oval(post.cap.x, post.cap.y + 22, 72, 19), with: .color(tone(0.05)))
                        context.fill(box(post.cap.x - 11, post.cap.y + 6, 22, 15, 3), with: .color(tone(0.19)))
                        draw(
                            oval(post.cap.x + Double(post.input?.xAxis.value ?? 0) * 6, post.cap.y, 50, 24),
                            lit: post.click?.isPressed == true ? 1 : 0, top: 0.32)
                    }
                    // The d-pad's dish with the cross standing in it, then the buttons of the face,
                    // each squeezed flat by the angle.
                    context.fill(oval(164.6, 36.5, 64, 19), with: .color(tone(0.05)))
                    let cross = [pad?.dpad.up, pad?.dpad.down, pad?.dpad.left, pad?.dpad.right]
                    let face: [(shape: Path, input: GCControllerButtonInput?)] = [
                        (oval(164.6, 33.5, 46, 11), cross.first { $0?.isPressed == true } ?? nil),
                        (oval(335.4, 44, 28, 11), pad?.buttonA), (oval(307.7, 47.8, 29, 13), pad?.buttonX),
                        (oval(369.5, 57.9, 29, 15), pad?.buttonB), (oval(341.7, 59.2, 30, 14.5), pad?.buttonY),
                        (box(248.4, 46.3, 22.7, 8, 3), pad?.buttonMenu),
                        (box(169.5, 47.7, 24, 7, 3), pad?.buttonOptions),
                        (box(194, 56.6, 56, 8, 3), pad?.buttonHome), (box(263, 54.7, 29, 8, 3), nil),
                        (box(153.7, 56.4, 28, 7.5, 3), nil),
                    ]
                    for button in face {
                        draw(button.shape, lit: button.input?.isPressed == true ? 1 : 0)
                    }
                    // The ends of the light strips show at the tips of the grips.
                    let tips = [[at(30.2, 104.6), at(15.8, 99.5)], [at(412.4, 102.1), at(424.5, 96.5)]]
                    for (tip, colors) in zip(tips, lights) {
                        strip(Path { $0.addLines(tip) }, 4, colors)
                    }
                    return
                }

                if view == 1 {
                    // The grips are rough below a slanting line, the middle is a smooth panel.
                    let rough = area([(0, 88), (49.6, 120.6), (104, 157), (104, 320), (0, 320)])
                    zone(rough, 0.1)
                    zone(mirrored(rough), 0.1)
                    zone(
                        area([
                            (105.1, 0), (105.1, 66.1), (103.6, 142.3), (114.7, 209.8), (135, 226.7), (305, 226.7),
                            (325.3, 209.8), (336.4, 142.3), (334.9, 66.1), (334.9, 0),
                        ]), 0.18)
                    zone(box(78, 0, 46, 66, 12), 0.27, lit: leftTrigger)
                    zone(box(316, 0, 46, 66, 12), 0.27, lit: rightTrigger)
                    zone(box(124, 0, 49, 46, 0), 0.23, lit: leftBumper)
                    zone(box(267, 0, 49, 46, 0), 0.23, lit: rightBumper)
                    // The cover with the pairing button, the trigger locks, the row of switches
                    // around the charging contacts, and the flap under them.
                    draw(box(153.3, 85.9, 132.7, 73.3, 6), lit: 0, top: 0.23)
                    draw(box(206.4, 86, 26, 10, 5), lit: 0)
                    draw(leaning(137.9, 109.5, 0.5, 9, 20), lit: 0)
                    draw(leaning(302.1, 109.5, -0.5, 9, 20), lit: 0)
                    for middle: Double in [172.6, 195.8, 244.2, 267.4] {
                        draw(box(middle - 10, 164.8, 20, 8, 4), lit: 0)
                    }
                    for middle: Double in [210.7, 220, 229.3] {
                        context.fill(circle(middle, 168.8, 2.6), with: .color(Color(red: 0.85, green: 0.66, blue: 0.3)))
                    }
                    draw(box(190.5, 190.5, 59, 31, 5), lit: 0, top: 0.22)
                    rear(2, leaning(117.6, 188.1, 0.37, 13, 41), at(74, 190))
                    rear(4, leaning(110.6, 237.8, 0.53, 13, 46), at(62, 250))
                    rear(1, leaning(322.4, 188.1, -0.37, 13, 41), at(366, 190))
                    rear(3, leaning(329.4, 237.8, -0.53, 13, 46), at(378, 250))
                    return
                }

                // The face plate above the grips, the smooth wedge in its middle, the bumpers.
                zone(area([(20, 113.2), (132.4, 212.2), (307.6, 212.2), (420, 113.2), (440, 0), (0, 0)]), 0.2)
                zone(area([(83, 20), (220, 155.8), (357, 20)]), 0.165)
                let bumper = area([
                    (55, 95), (65.8, 67.3), (78, 53.7), (114.4, 43), (165.4, 36.2), (175, 35.7), (175, 0), (55, 0),
                ])
                zone(bumper, 0.26, lit: leftBumper)
                zone(mirrored(bumper), 0.26, lit: rightBumper)

                rear(5, leaning(169.3, 77.5, 0.78), at(152, 60))
                rear(6, leaning(270.7, 77.5, -0.78), at(288, 60))
                stick(0, 105.6, 106.2, pad?.leftThumbstick, pad?.leftThumbstickButton)
                stick(1, 278.7, 171.8, pad?.rightThumbstick, pad?.rightThumbstickButton)
                // The d-pad sits in a dish; the pill under it all is the pairing button, not an input.
                context.fill(circle(164, 175.2, 35), with: .color(tone(0.05)))
                context.fill(box(155, 166.2, 18, 18, 2), with: .color(tone(0.3)))
                draw(box(208.5, 196, 22, 10, 5), lit: 0)
                // Where the maker's logo glows a plain dot stands in for it: a ring drawn as
                // wide as itself.
                context.fill(circle(220, 128, 11), with: .color(tone(0.05)))
                strip(circle(220, 128, 4), 8, lights[2])
                let buttons: [(shape: Path, input: GCControllerButtonInput?)] = [
                    (box(153.5, 142.7, 21, 24), pad?.dpad.up), (box(153.5, 183.7, 21, 24), pad?.dpad.down),
                    (box(131.5, 164.7, 24, 21), pad?.dpad.left), (box(172.5, 164.7, 24, 21), pad?.dpad.right),
                    (
                        area([(194.6, 63.9), (201.9, 57.6), (238.1, 57.6), (245.4, 63.9), (220, 88.7)]),
                        pad?.buttonHome
                    ),
                    (leaning(183.9, 104.8, 0.78), pad?.buttonOptions),
                    (leaning(256.1, 104.8, -0.78), pad?.buttonMenu),
                ]
                for button in buttons {
                    draw(button.shape, lit: button.input?.isPressed == true ? 1 : 0)
                }
                let letters: [(name: String, at: CGPoint, input: GCControllerButtonInput?)] = [
                    ("A", at(330.7, 136.4), pad?.buttonA), ("B", at(359.4, 107.7), pad?.buttonB),
                    ("X", at(302, 106.2), pad?.buttonX), ("Y", at(330.7, 79.5), pad?.buttonY),
                ]
                for letter in letters {
                    let pressed = letter.input?.isPressed == true
                    draw(circle(letter.at.x, letter.at.y, 14.5), lit: pressed ? 1 : 0)
                    context.draw(
                        Text(letter.name).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(pressed ? 1 : 0.65)),
                        at: letter.at)
                }
                drawOnTop(in: context)
            }
            .aspectRatio(440.0 / 320, contentMode: .fit)
            .accessibilityLabel(pad == nil ? "Controller picture, no controller" : "Controller picture, live input")
            if turns {
                views
            }
        }
        // The picture turns to what is marked: M1...M4 are on the back, a trigger shows from the
        // top, the rest is on the front. When the mark goes away it stays as it is turned.
        .onChange(of: side, initial: true) {
            view = side ?? view
        }
    }
}

// Apart from the drawing above only to keep that one within a length that still reads.
extension ControllerPicture {
    /// The views' tabs. The line under them shows for the mirrored back only and keeps its place.
    private var views: some View {
        Group {
            Tabs(names: ["Front", "Back", "Top"], selection: $view)
            Text("Mirrored, as if seen through the controller in your hands: left stays on the left.")
                .font(.callout).foregroundStyle(.secondary).opacity(view == 1 ? 1 : 0).accessibilityHidden(view != 1)
        }
    }

    /// What lies on top of the front's parts: the marks printed on the small buttons, and the
    /// motors, two in the grips and two at the triggers, in the controller's order. A motor is a
    /// dot with two rings going out from it; the marked one is bright.
    private func drawOnTop(in context: GraphicsContext) {
        for mark in ControllerOutline.frontMarks {
            let place = CGAffineTransform(translationX: mark.middle.x, y: mark.middle.y).rotated(by: mark.lean)
            context.fill(mark.shape.applying(place), with: .color(.white.opacity(0.35)))
        }
        for (index, place) in [at(48, 278), at(392, 278), at(62, 68), at(378, 68)].enumerated() where motors {
            let bright = motor == index ? 1 : 0.45
            var rings = context
            rings.addFilter(.shadow(color: Theme.accent.opacity(motor == index ? 0.7 : 0), radius: 5))
            rings.fill(circle(place.x, place.y, 12), with: .color(Theme.accent.opacity(bright)))
            for (radius, share) in [(20.0, 0.6), (28, 0.3)] {
                rings.stroke(
                    circle(place.x, place.y, radius), with: .color(Theme.accent.opacity(bright * share)),
                    lineWidth: 4)
            }
        }
    }

    /// The view that shows what is marked, if anything is.
    private var side: Int? {
        if let button = marked ?? outlined.first {
            return button < 5 ? 1 : 0
        }
        return markedTrigger != nil ? 2 : markedStick != nil || motors ? 0 : nil
    }
}
