import SwiftUI

/// The shapes the story is told with, in the 1200 × 820 space the scenes were drawn in.
extension GraphicsContext {
    func fill(_ color: Int, _ corners: [Double]) {
        var path = Path()
        path.addLines(stride(from: 0, to: corners.count, by: 2).map { CGPoint(x: corners[$0], y: corners[$0 + 1]) })
        path.closeSubpath()
        fill(path, with: .color(Color(color)))
    }

    func glow(at center: CGPoint, radius: Double, color: Color) {
        fill(Path(circle: center, radius), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: center, startRadius: 0, endRadius: radius))
    }

    /// Rings around a bright point, the way a sound leaves one.
    func ripple(at center: CGPoint, radius: Double, color: Color) {
        for i in 0...3 {
            stroke(Path(circle: center, radius * (1 + Double(i) * 0.54)), with: .color(color.opacity(0.91 - Double(i) * 0.22)), lineWidth: i == 0 ? 2 : 1.2)
        }
        glow(at: center, radius: radius * 1.7, color: color.opacity(0.48))
        fill(Path(circle: center, radius * 0.7), with: .color(color))
    }

    /// Someone on foot, 97 points tall at a scale of 1, with the ground at `foot`.
    func figure(_ figure: Figure, foot: CGPoint, scale: Double) {
        var context = self
        context.translateBy(x: foot.x, y: foot.y)
        context.scaleBy(x: scale, y: scale)
        switch figure {
        case .hiker: context.hiker()
        case .person: context.person()
        }
    }

    enum Figure { case hiker, person }

    private func hiker() {
        let dark = 0x0B1E31
        fill(dark, [-9, -52, 9, -52, 14, -28, 14, -6, 21, -2, 21, 0, 9, 0, 6, -24, -1, -35, -6, -21, -12, -4, -8, 0, -21, 0, -14, -24])
        fill(0x2A3A4B, [-8, -45, 1, -46, -6, -20, -14, -5, -11, -21])
        fill(0xE34F32, [-12, -72, -6, -78, 5, -79, 12, -74, 15, -57, 11, -45, -14, -47])
        fill(0xFF9B46, [0, -77, 9, -77, 14, -70, 18, -58, 27, -65, 30, -61, 19, -51, 13, -51, 5, -62])
        fill(0x102138, [26, -66, 31, -68, 33, -64, 30, -60, 27, -60])
        fill(dark, [31, -67, 32.5, -67, 38, 0, 36.5, 0])
        fill(Path(circle: CGPoint(x: 1, y: -85), 8), with: .color(Color(dark)))
        fill(0xFFBD74, [4, -90, 9, -89, 11, -85, 9, -84, 8, -81, 4, -81])
        fill(0xCB4028, [-8, -87, -8, -93, -2, -97, 6, -96, 10, -90, 15, -88, 7, -87])
        fill(0xF97233, [-8, -87, -4, -89, 6, -90, 12, -85, 3, -84])
        fill(0x1B3344, [-16, -72, -11, -79, -1, -78, 2, -73, 0, -55, -4, -49, -20, -52, -21, -66])
        fill(0x406072, [-22, -69, -16, -72, -11, -71, -12, -56, -19, -55, -22, -60])
        fill(0x101E32, [-21, -65, -12, -64, -12, -62, -22, -64])
        fill(Path(roundedRect: CGRect(x: -24, y: -79, width: 22, height: 7), cornerRadius: 3), with: .color(Color(0x214C55)))
        fill(Path(circle: CGPoint(x: -21, y: -75.5), 3.5), with: .color(Color(0x5C8E83)))
    }

    /// Someone in ordinary clothes, reaching toward what the idea is about.
    private func person() {
        let dark = 0x0B1E31
        fill(dark, [-9, -50, 8, -50, 9, -27, 11, -5, 18, -2, 18, 0, 5, 0, 1, -27, -1, -38, -4, -25, -8, -4, -2, -1.5, -2, 0, -15, 0, -13, -26])
        fill(0x2A3A4B, [-8, -45, 0, -46, -4, -26, -9, -5, -11, -24])
        fill(0xC8492F, [-13, -70, -17, -58, -16, -44, -11, -43, -11, -57, -8, -68])
        fill(0xE34F32, [-13, -71, -7, -78, 5, -78, 11, -72, 11, -58, 9, -45, -12, -46])
        fill(0xFF9B46, [2, -77, 9, -76, 17, -72, 30, -83, 33, -79, 18, -64, 8, -66, 3, -70])
        fill(0xFFBD74, [30, -84, 34, -88, 37, -86, 36, -82, 33, -79])
        fill(0xFFBD74, [-2, -80, 4, -80, 4, -75, -2, -76])
        fill(Path(circle: CGPoint(x: 1, y: -86), 7.5), with: .color(Color(0xFFBD74)))
        fill(dark, [-8, -84, -9, -91, -4, -96, 3, -96, 9, -91, 7, -89, 1, -90, -1, -84, -4, -79, -8, -79])
        fill(Path(circle: CGPoint(x: -9.5, y: -90), 4), with: .color(Color(dark)))
    }
}

extension Path {
    init(circle center: CGPoint, _ radius: Double) {
        self.init(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
