import StudioArt
import SwiftUI

/// Where everything goes in a window.
///
/// The screens were drawn at 1200 × 820. Titles keep their distance from the top and words keep
/// theirs from the bottom, both in units that grow with the window and with the person's text size.
/// What's left between them is the drawing's, so bigger text makes the drawing shorter. Controls stop
/// growing when they'd no longer fit. Words that scroll never have to.
struct Layout: Equatable {
    let size: CGSize
    /// The coordinate space the land is drawn in.
    static let window = "window"
    /// How much bigger text and controls are than they were drawn.
    let unit: Double
    /// The same for titles. They start out big, so they grow by a third of what the rest does and leave the drawing its room.
    let titleUnit: Double
    /// The same for words that scroll, which can be as big as they were asked to be.
    let wordUnit: Double

    init(_ size: CGSize = CGSize(width: 1200, height: 820), textScale: Double = 1) {
        self.size = size
        let window = min(max(min(size.width / 1200, size.height / 820), 0.86), 1.3)
        // However big the text, the header, a title and the controls have to fit.
        unit = min(window * textScale, max(size.height / 560, 0.86), max(size.width / 700, 0.86))
        titleUnit = window + (unit - window) / 3
        wordUnit = max(unit, window * textScale)
    }

    static let header = 72.0
    /// A height measured from the top of the drawing. Below the header it's titles that decide it.
    func top(_ y: Double) -> Double { min(y, Self.header) * unit + max(y - Self.header, 0) * titleUnit }
    /// A height that keeps its distance from the bottom.
    func bottom(_ y: Double) -> Double { size.height - (820 - y) * unit }
    var middle: Double { size.width / 2 }

    /// Where each pose has to have faded into ink.
    var horizons: [Double] { [bottom(535.46), bottom(552), bottom(552), bottom(552), bottom(690)] }
    func fit(_ pose: Pose) -> Fit { Fit(pose, in: size, horizon: horizons[pose.rawValue]) }

    /// The width text can take before its lines get hard to follow.
    var textWidth: Double { min(870 * unit, size.width - 56 * unit) }
    /// Whether the hills and the sun come up behind the title, as they do in a narrow window or with bigger text.
    var isCrowded: Bool { unit > titleUnit * 1.04 || size.width < 1000 * titleUnit }
    /// Too narrow for the filmstrip's three frames.
    var isNarrow: Bool { size.width < 762 * unit }

    func body(_ size: Double, _ weight: Font.Weight = .regular) -> Font { .system(size: size * unit, weight: weight) }
    /// For words that scroll.
    func words(_ size: Double, _ weight: Font.Weight = .regular) -> Font { .system(size: size * wordUnit, weight: weight) }
    func serif(_ size: Double) -> Font { .system(size: size * unit, weight: .medium, design: .serif) }
    func title(_ size: Double) -> Font { .system(size: size * titleUnit, weight: .medium, design: .serif) }
    func mono(_ size: Double, _ weight: Font.Weight = .regular) -> Font { .system(size: size * unit, weight: weight, design: .monospaced) }
}

/// The order VoiceOver reads a screen in, whatever it draws first: what it asks or says, the person's
/// words, what can be done, what else is there, and then the header.
enum Reading {
    static let title = 6.0, words = 5.0, actions = 4.0, extras = 3.0
}

private struct LayoutKey: EnvironmentKey { static let defaultValue = Layout() }
/// Set for screenshots, so nothing on screen depends on when they're taken or where the pointer is.
private struct IsHeldKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var layout: Layout {
        get { self[LayoutKey.self] }
        set { self[LayoutKey.self] = newValue }
    }
    var isHeld: Bool {
        get { self[IsHeldKey.self] }
        set { self[IsHeldKey.self] = newValue }
    }
}
