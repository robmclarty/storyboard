import SwiftUI

extension Color {
    public init(_ hex: Int) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }

    /// Text on light sky.
    public static let ink = Color(0x162538)
    /// What every scene fades into.
    public static let deep = Color(0x0C1B2A)
    public static let paper = Color(0xFFFAF0)
    /// The spec's mint. SwiftUI has a different colour by that name.
    public static let aqua = Color(0x79E3D1)
    public static let apricot = Color(0xFFB384)
    public static let lilac = Color(0xC6B6FF)
}

/// The three accents a phrase can wear. Each always comes with a label, a shape or an underline too.
public enum Accent {
    /// On ink.
    public static let light = [Color.aqua, .apricot, .lilac]
    /// On the hills, where a pin's dot sits.
    public static let pin = [Color(0x76E1CC), Color(0xFFB386), Color(0xC9B2FF)]
    /// On paper.
    public static let dark = [Color(0x126A64), Color(0xA54727), Color(0x6246A6)]

    static let pinHex = [0x76E1CC, 0xFFB386, 0xC9B2FF]
}

/// A colour as the shaders take it.
func rgba(_ hex: Int, _ alpha: Double = 1) -> SIMD4<Float> {
    SIMD4(Float((hex >> 16) & 255) / 255, Float((hex >> 8) & 255) / 255, Float(hex & 255) / 255, Float(alpha))
}
