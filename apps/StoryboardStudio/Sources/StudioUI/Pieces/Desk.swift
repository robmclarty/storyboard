import StudioArt
import SwiftUI

/// Where something is read closely: a title, a dark sheet that takes the room between, and what can be done about it.
struct Desk<Card: View, Foot: View>: View {
    let eyebrow: String
    let heading: String
    /// The card, given how much height it can have.
    @ViewBuilder let card: (Double) -> Card
    @ViewBuilder let foot: Foot
    @Environment(\.layout) private var layout

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 14 * layout.unit) {
                Eyebrow(eyebrow).opacity(0.84).lineLimit(1)
                Heading(heading).lineLimit(1)
            }
            .foregroundStyle(Color.paper).modifier(Legible(isOnDark: true)).position(x: layout.middle, y: layout.top(153)).accessibilitySortPriority(Reading.title)
            VStack(spacing: 0) {
                Color.clear.frame(height: layout.top(211))
                GeometryReader { room in
                    Sheet { card(room.size.height).padding(27 * layout.unit) }
                        .frame(width: layout.cardWidth).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .accessibilitySortPriority(Reading.words)
                foot.padding(.top, 26 * layout.unit).accessibilitySortPriority(Reading.actions)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

extension Layout {
    var cardWidth: Double { min(808 * unit, size.width - 48 * unit) }
    /// What's left inside a card's edges.
    var cardText: Double { cardWidth - 54 * unit }
}

/// The buttons under a card and the line below them, with whatever went wrong above.
struct DeskFoot<Buttons: View>: View {
    let studio: Studio
    let note: String
    @ViewBuilder let buttons: Buttons
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }

    var body: some View {
        VStack(spacing: 0) {
            if let problem = idea.problem { ProblemBar(problem: problem, studio: studio).padding(.bottom, 14 * layout.unit) }
            if let work = idea.work {
                WorkLine(work: work) { idea.stopWork() }
            } else {
                HStack(spacing: 14 * layout.unit) { buttons }
            }
            Text(note).font(layout.body(14)).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center).lineLimit(2)
                .frame(maxWidth: layout.textWidth).frame(height: 60 * layout.unit).padding(.bottom, 7 * layout.unit)
        }
    }
}

/// A card's top line: what it is on the left, and how it stands on the right.
struct CardHeader<Trailing: View>: View {
    let title: String
    let icon: String
    var full: String?
    @ViewBuilder let trailing: Trailing
    @Environment(\.layout) private var layout

    var body: some View {
        HStack(spacing: 12 * layout.unit) {
            Label { Text(title).lineLimit(1).truncationMode(.middle) } icon: { Image(systemName: icon) }
                .font(layout.mono(15, .medium)).help(full ?? title).accessibilityLabel(full ?? title)
            Spacer(minLength: 0)
            trailing.font(layout.body(14, .semibold)).lineLimit(1)
        }
    }
}

/// Scrolls when it has to, and fades at whichever edge has more past it. It takes no more height than it needs.
struct Fading<Content: View>: View {
    let maxHeight: Double
    @ViewBuilder let content: Content
    @State private var more = More()

    private struct More: Equatable { var above = false, below = false }

    var body: some View {
        ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: More.self) { More(above: $0.visibleRect.minY > 2, below: $0.visibleRect.maxY < $0.contentSize.height - 2) } action: { more = $1 }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(more.above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: 22)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(more.below ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 22)
                }
            }
            .frame(maxHeight: maxHeight).fixedSize(horizontal: false, vertical: true)
    }
}

/// A smaller button, for inside a card.
struct Small: View {
    let title: String
    let action: () -> Void
    @Environment(\.layout) private var layout

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) { Text(title).font(layout.body(13, .semibold)).padding(.horizontal, 12 * layout.unit).frame(height: 28 * layout.unit).fixedSize() }.buttonStyle(Capped(isMain: false))
    }
}
