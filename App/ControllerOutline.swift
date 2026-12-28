// The controller's outlines for its picture, traced from photos of the real controller: the
// front and the back from the maker's product photos, the top from a review's photo taken from
// the side of the triggers. All on the picture's 440 x 320 sheet.

import SwiftUI

enum ControllerOutline {
    /// An outline as "x,top,bottom" columns from left to right: where the shape begins and ends
    /// in that column.
    static func trace(_ text: String) -> [[Double]] {
        text.split(whereSeparator: \.isWhitespace).map { $0.split(separator: ",").compactMap { Double($0) } }
    }

    /// Traced columns as one closed shape, the corners between them rounded off.
    static func shell(_ columns: [[Double]]) -> Path {
        let ring =
            columns.map { CGPoint(x: $0[0], y: $0[1]) } + columns.reversed().map { CGPoint(x: $0[0], y: $0[2]) }
        func between(_ index: Int) -> CGPoint {
            let from = ring[index % ring.count]
            let next = ring[(index + 1) % ring.count]
            return CGPoint(x: (from.x + next.x) / 2, y: (from.y + next.y) / 2)
        }
        var shell = Path()
        shell.move(to: between(ring.count - 1))
        for index in ring.indices {
            shell.addQuadCurve(to: between(index), control: ring[index])
        }
        shell.closeSubpath()
        return shell
    }

    static let front = trace(
        """
        15.7,230.1,264 16.1,226.7,266.7 17.1,218.5,272.4 19.1,206.9,279.1 21.6,194.8,285.2 25,180.9,291.4
        28.9,166.6,296.8 33.7,150.6,301.8 39.1,134,305.9 45.1,116.9,309.3 51.9,98.6,312.1 59.2,79.3,312.8
        67.1,63.4,309.3 75.6,54.2,301.9 84.5,44.7,292 94,38.8,280 104,34.2,268.8 114.3,30.8,263.4
        125,28.1,244.5 136.2,26.4,239.2 147.6,27.4,238.1 159.2,33.7,238.1 171.2,35.8,238 183.1,35.8,238
        195.4,35.8,238 207.7,35.8,238 220,35.8,238 232.3,35.8,238 244.6,35.8,238 256.9,35.8,238
        268.8,35.8,238 280.8,33.8,238.1 292.4,27.6,238.1 303.8,26.4,239.2 315,28.1,244.4 325.7,30.6,263.3
        336,34.2,268.8 346,38.7,279.8 355.5,44.5,292 364.4,53.8,301.8 372.9,63.3,309.3 380.8,78.8,312.8
        388.1,97.8,312.1 394.9,116.2,309.4 400.9,133.7,305.9 406.3,150.1,301.9 411.1,166.1,297
        415,180.4,291.6 418.4,194.1,285.4 420.9,206,279.5 422.9,217.6,272.9 423.9,225.5,267.4 424.3,228.7,265
        """)

    /// The back, already turned so that the left hand's side is on the left.
    static let back = trace(
        """
        15.4,248.9,265.7 15.7,244.6,268.7 16.8,236,273.8 18.7,224.1,280.7 21.4,210.8,287.8 24.6,197.6,293.8
        28.6,182.9,298.9 33.4,167.5,303 38.9,150.3,306.5 44.9,132.8,309.2 51.6,114.4,311.1 58.9,94.5,309.5
        66.8,73.6,303.5 75.3,63.9,295 84.3,41.2,284.6 93.7,31.5,273.3 103.8,27.6,264.6 114.1,27.2,254.7
        124.8,32.2,237.5 136,30.4,227.6 147.5,29.7,223.7 159.2,34.7,223.2 171,38.7,223.2 183,38.7,223.2
        195.4,38.6,223 207.6,38.6,223 220,38.6,223 232.4,38.4,222.9 244.6,38.4,222.9 257,38.4,222.9
        269,38.4,222.9 280.8,33.4,222.9 292.5,29,223.2 304,30.1,226.9 315.2,31.7,236.3 325.9,26.2,253.3
        336.2,27.1,263.7 346.3,31.5,271.7 355.7,42.4,282.8 364.7,63.1,293.3 373.2,74.8,301.8 381.1,95.5,307.8
        388.4,115,310.4 395.1,133.2,308.5 401.1,150.5,305.6 406.6,167.1,302.1 411.4,182.4,298
        415.4,196.7,293.1 418.6,209.6,287.4 421.3,222.5,280.5 423.2,234.4,273.3 424.3,243.2,267.4
        424.6,247.4,264.4
        """)

    /// The top, seen from the side of the triggers and turned like the back; the picture shows it
    /// upside down, triggers at the top. The sticks and the
    /// d-pad stand up in front of the far edge in the photo: there the edge runs straight between
    /// the points seen on both sides of them.
    static let top = trace(
        """
        15.6,89.1,104.9 16.2,86.7,107.9 16.8,84.9,111 19.2,78.8,122.5 21.7,75.2,129.8 24.7,71.5,135.8
        28.9,67.9,141.9 33.8,64.9,146.1 39.3,61.8,149.8 45.3,58.8,152.8 52,56.4,159.5 59.3,53.3,173.4
        67.2,50.9,181.9 75.7,47.3,188.6 84.7,46.5,192.2 93.8,46,195.3 104.2,45,196.5 114.5,44,194.7
        124.8,43,175.2 136.3,42,164.9 147.2,41,163.1 159.3,40,163.1 170.9,39,162.5 183,38,162.5
        195.1,37,162.5 207.9,36.4,162.5 220,34.5,162.5 232.1,35.8,162.5 244.9,36,161.9 257,36,161.9
        269.1,36,161.9 280.7,36.5,161.9 292.8,36.5,161.9 303.7,37,161.9 315.2,37.6,166.2 325.5,38.8,183.7
        335.8,39.4,194.7 346.2,42.4,194.1 355.3,44.2,192.2 364.3,46.7,189.8 372.8,49.1,185 380.7,51.5,177.7
        388,53.9,168 394.7,57,152.2 400.7,59.4,147.3 406.2,62.4,143.7 411.1,65.5,139.5 415.3,69.7,133.4
        418.3,72.7,127.3 420.8,77,120.1 423.2,82.5,108.5 423.8,84.3,104.9 424.4,86.7,101.9
        """)

    /// The marks printed on the four small buttons of the front: the middle of the button, its
    /// lean, and the mark drawn around that middle before it leans. View has two squares, Menu
    /// three lines, M6 three bars. On M5 the maker prints the logo of its software: a plain
    /// hexagon stands in for it.
    static let frontMarks: [(middle: CGPoint, lean: Double, shape: Path)] = {
        let pen = StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
        var squares = Path()
        squares.addLines([(-1, 1), (-5, 1), (-5, -5), (1, -5), (1, -1)].map { CGPoint(x: $0.0, y: $0.1) })
        squares.addRect(CGRect(x: -1, y: -1, width: 6, height: 6))
        var lines = Path()
        var bars = Path()
        for (step, top) in zip([-3.5, 0, 3.5], [-2.0, -2, -4]) {
            lines.move(to: CGPoint(x: -4.5, y: step))
            lines.addLine(to: CGPoint(x: 4.5, y: step))
            bars.move(to: CGPoint(x: step, y: top))
            bars.addLine(to: CGPoint(x: step, y: 3))
        }
        var hexagon = Path()
        hexagon.addLines((0..<6).map { CGPoint(x: 5 * cos(Double($0) * .pi / 3), y: 5 * sin(Double($0) * .pi / 3)) })
        hexagon.closeSubpath()
        return [
            (CGPoint(x: 183.9, y: 104.8), 0.78, squares.strokedPath(pen)),
            (CGPoint(x: 256.1, y: 104.8), -0.78, lines.strokedPath(pen)),
            (CGPoint(x: 169.3, y: 77.5), 0.78, hexagon),
            (CGPoint(x: 270.7, y: 77.5), -0.78, bars.strokedPath(StrokeStyle(lineWidth: 2.2, lineCap: .round))),
        ]
    }()

    /// The corners of the left and the right trigger in the top view.
    static let topTriggers: [[(Double, Double)]] = [
        [
            (113.4, 127.8), (51.6, 115.2), (50.9, 150), (57.9, 172.7), (78.1, 190.4), (100.8, 196.7),
            (116, 192.9), (119.7, 162.6), (121, 134.9),
        ],
        [
            (391.4, 114.7), (329.1, 127.8), (326.6, 175.2), (330.4, 192.9), (345.5, 194.9), (365.7, 187.8),
            (383.4, 165.1), (390.9, 139.9),
        ],
    ]

    /// The corners of the left and the right bumper in the top view.
    static let topBumpers: [[(Double, Double)]] = [
        [(170.2, 83.1), (78.1, 83.9), (57.9, 99.5), (51.6, 114.7), (113.4, 127.3), (122.3, 122.7), (170.2, 122.7)],
        [(275.4, 83.1), (365.7, 83.9), (387.1, 99.5), (391.4, 114.2), (330.4, 126), (322.8, 122.2), (275.4, 122.2)],
    ]
}
