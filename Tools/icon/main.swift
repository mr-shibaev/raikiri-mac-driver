// Draws the app's icon from the app's own picture of the controller and writes it, in every
// size macOS asks for, into App/Assets.xcassets. Run `make icon` after the picture changes.

import AppKit
import SwiftUI

let folder = "App/Assets.xcassets/AppIcon.appiconset"
let width = 700.0
// The shape of a macOS icon: a rounded square of 824 in a sheet of 1024.
let icon = ZStack {
    RoundedRectangle(cornerRadius: 185, style: .continuous)
        .fill(
            LinearGradient(
                // Nearly white, so that the dark controller and its violet lights both stand out.
                colors: [.white, Color(red: 0.94, green: 0.94, blue: 0.95)],
                startPoint: .top, endPoint: .bottom)
        )
        .frame(width: 824, height: 824)
    // The picture's sheet is 440 by 320 with the switch of its views under it: only the sheet
    // is kept.
    ControllerPicture()
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .frame(height: width * 320 / 440, alignment: .top)
        .clipped()
        // The grips are the heavy part of the drawing: lifted, it looks centered.
        .offset(y: -22)
}
.frame(width: 1024, height: 1024)
.environment(\.colorScheme, .dark)

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    let renderer = ImageRenderer(content: icon)
    renderer.scale = Double(pixels) / 1024
    guard let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { fatalError("could not draw the icon at \(pixels) pixels") }
    try data.write(to: URL(fileURLWithPath: "\(folder)/icon_\(pixels).png"))
}
