// scripts/make_icon_artwork.swift — draws SwiftDeck's icon master, Resources/IconArtwork.png.
// DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift scripts/make_icon_artwork.swift
// then `swift scripts/make_icons.swift` builds the iconset, AppIcon.icns and the Dock resources from it.
import AppKit
import SwiftUI

/// SwiftDeck's icon master: a deck of cards fanned behind a controller, on a night-blue to violet field.
struct Artwork: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.09, blue: 0.26), Color(red: 0.27, green: 0.13, blue: 0.47),
                                    Color(red: 0.05, green: 0.45, blue: 0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color.white.opacity(0.22), .clear], center: .init(x: 0.5, y: 0.42),
                           startRadius: 10, endRadius: 560)
            // The deck: three cards fanned behind the controller.
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 70, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.30 - Double(index) * 0.07),
                                                  Color.white.opacity(0.10)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 70, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.45 - Double(index) * 0.1), lineWidth: 6))
                    .frame(width: 560, height: 760)
                    .rotationEffect(.degrees(Double(index - 1) * 13))
                    .offset(x: CGFloat(index - 1) * 70, y: -40)
            }
            Image(systemName: "gamecontroller.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 720)
                .foregroundStyle(LinearGradient(colors: [.white, Color(red: 0.86, green: 0.9, blue: 1)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.45), radius: 30, y: 18)
                .shadow(color: Color(red: 0.6, green: 0.8, blue: 1).opacity(0.5), radius: 50)
                .offset(y: 150)
        }
        .frame(width: 1254, height: 1254)
    }
}

let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/IconArtwork.png")
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Artwork())
    renderer.scale = 1
    renderer.isOpaque = true
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
        fatalError("Could not render the icon artwork")
    }
    try! png.write(to: output)
    print("Wrote \(output.path)")
}
