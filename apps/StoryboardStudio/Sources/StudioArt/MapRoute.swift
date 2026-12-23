import SwiftUI

/// Where things stand on the map, in the space it was drawn in. They never move when an answer changes.
public enum MapPlaces {
    /// Each answer's landmark, in the order they're asked.
    public static let landmarks = [CGPoint(x: 206, y: 414), CGPoint(x: 598, y: 306), CGPoint(x: 938, y: 451)]
    /// Where an answer's phrases stand on its island, around whatever its landmark stands for.
    public static let markers = [
        [CGPoint(x: 141, y: 490), CGPoint(x: 298, y: 341), CGPoint(x: 322, y: 462)],
        [CGPoint(x: 528, y: 366), CGPoint(x: 669, y: 266), CGPoint(x: 668, y: 372)],
        [CGPoint(x: 1024, y: 507), CGPoint(x: 879, y: 397), CGPoint(x: 852, y: 510)],
    ]
}

/// The dotted line between the islands, in the order the questions were asked.
public struct MapRoute: View {
    let fit: Fit
    let isInstant: Bool
    @State private var isDrawn = false

    public init(_ fit: Fit, isInstant: Bool) {
        self.fit = fit
        self.isInstant = isInstant
    }

    public var body: some View {
        RouteLine(progress: isDrawn || isInstant ? 1 : 0, fit: fit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // It sets off once the camera is nearly overhead.
            .onAppear { withAnimation(isInstant ? nil : .easeInOut(duration: 0.8).delay(0.35)) { isDrawn = true } }
    }
}

private struct RouteLine: View, Animatable {
    var progress: Double
    let fit: Fit

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            guard progress > 0 else { return }
            context.translateBy(x: fit.origin.x, y: fit.origin.y)
            context.scaleBy(x: fit.scale, y: fit.scale)
            let places = MapPlaces.landmarks
            var route = Path()
            route.move(to: places[0])
            route.addCurve(to: places[1], control1: CGPoint(x: 358, y: 620), control2: CGPoint(x: 435, y: 266))
            route.addCurve(to: places[2], control1: CGPoint(x: 776, y: 329), control2: CGPoint(x: 674, y: 559))
            let shown = route.trimmedPath(from: 0, to: progress)
            context.stroke(shown, with: .color(Color.deep.opacity(0.57)), lineWidth: 5.5)
            context.stroke(shown, with: .color(Color(0xFFEFC6)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, dash: [2, 10]))
        }
    }
}
