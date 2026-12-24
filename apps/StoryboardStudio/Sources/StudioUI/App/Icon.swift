import AppKit
import StudioArt
import SwiftUI

/// The app's icon, drawn from its own opening screen. `scripts/build` makes the icon file from it.
@MainActor
enum Icon {
    static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: Art())
                renderer.scale = Double(size * scale) / 1024
                guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
                try Shots.write(image, to: folder.appending(path: "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
            }
        }
    }

    /// On the system's grid: a shape 824 points across in 1024, with room round it for a shadow.
    private struct Art: View {
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 185.4, style: .continuous), size = CGSize(width: 824, height: 824)
            let land = Scenery(pose: .capture, wind: .steady(0.62), horizons: [650, 650, 650, 650, 650], heldTime: 3.7)
            ZStack {
                if let picture = Still.image(of: land, size: size, pixels: 2) { Image(decorative: picture, scale: 2) }
                ZStack {
                    ForEach(0..<3, id: \.self) { bar in
                        RoundedRectangle(cornerRadius: 27).fill(.white).frame(width: 54, height: [153.0, 225, 171][bar]).offset(x: Double(bar - 1) * 76)
                    }
                }
                .rotationEffect(.degrees(22)).compositingGroup().shadow(color: Color.deep.opacity(0.5), radius: 24, y: 10).offset(y: 196)
            }
            .frame(width: size.width, height: size.height).clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 3))
            .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
            .frame(width: 1024, height: 1024)
        }
    }
}
