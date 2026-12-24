import StudioArt
import SwiftUI

/// The mark and name, the three places, and a new idea.
struct Header: View {
    let studio: Studio
    /// Dark enough behind it for light text.
    let isDark: Bool
    /// Where the window's own buttons end.
    let inset: Double
    @Environment(\.layout) private var layout
    @Namespace private var tabs

    private var idea: Idea { studio.idea }
    private var tint: Color { isDark ? .white : .ink }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    brand(isShort: false)
                    brand(isShort: true)
                }
                .padding(.leading, start).frame(width: side, alignment: .leading)
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    corners(isShort: false)
                    corners(isShort: true)
                }
                .padding(.trailing, 28 * layout.unit).frame(width: side, alignment: .trailing)
            }
            tabBar
        }
        .frame(width: layout.size.width, height: 72 * layout.unit).foregroundStyle(tint)
        .background { Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture()).allowsWindowActivationEvents(true) }
    }

    private var start: Double { max(28 * layout.unit, inset) }
    /// What there is on either side of the tabs, which stay in the middle of the window.
    private var side: Double { max((layout.size.width - 322 * layout.unit) / 2 - 12 * layout.unit, 60) }

    private func corners(isShort: Bool) -> some View {
        HStack(spacing: 10 * layout.unit) {
            if !idea.isDemo { project(isShort: isShort) }
            fresh(isShort: isShort)
        }
    }

    private func brand(isShort: Bool) -> some View {
        HStack(spacing: 8 * layout.unit) {
            ZStack {
                ForEach(0..<3, id: \.self) { bar in
                    RoundedRectangle(cornerRadius: 3 * layout.unit).fill(.foreground)
                        .frame(width: 6 * layout.unit, height: [17.0, 25, 19][bar] * layout.unit).offset(x: Double(bar - 1) * 8 * layout.unit)
                }
            }
            .rotationEffect(.degrees(22)).frame(width: 28 * layout.unit, height: 28 * layout.unit)
            if !isShort { Text("Storyboard").font(layout.body(19, .bold)).tracking(-0.6 * layout.unit).fixedSize() }
        }
        .accessibilityElement().accessibilityLabel("Storyboard Studio").accessibilityAddTraits(.isImage)
    }

    private enum Tab: CaseIterable {
        case capture, map, brief
        var title: String { ["Capture", "Idea map", "Brief"][index] }
        var icon: String { ["waveform", "point.3.connected.trianglepath.dotted", "doc.text"][index] }
        private var index: Int { Tab.allCases.firstIndex(of: self)! }
    }

    private var current: Tab {
        switch idea.place {
        case .capture: .capture
        case .map: .map
        case .scene, .handoff, .plan: .brief
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2 * layout.unit) {
            ForEach(Tab.allCases, id: \.self) { tab in
                Button { open(tab) } label: {
                    HStack(spacing: 7 * layout.unit) {
                        Image(systemName: tab.icon).accessibilityHidden(true)
                        Text(tab.title)
                        if tab == .brief, idea.hasNews { Circle().fill(Color(0xF97233)).frame(width: 7 * layout.unit).accessibilityLabel("Something new") }
                    }
                    .font(layout.body(13, .semibold)).foregroundStyle(tab == current ? (isDark ? Color.ink : .white) : tint.opacity(0.83))
                    .padding(.horizontal, 17 * layout.unit).frame(height: 33 * layout.unit)
                    .background { if tab == current { Capsule().fill(tint).matchedGeometryEffect(id: "tab", in: tabs) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(Plain()).contentShape(.focusEffect, Capsule()).accessibilityAddTraits(tab == current ? .isSelected : [])
            }
        }
        .padding(4 * layout.unit).background(tint.opacity(isDark ? 0.12 : 0.065), in: Capsule())
        .accessibilityElement(children: .contain).accessibilityLabel("Views")
    }

    private func open(_ tab: Tab) {
        switch tab {
        case .capture: idea.openCapture()
        case .map: idea.openMap()
        case .brief: idea.openBrief()
        }
    }

    private func fresh(isShort: Bool) -> some View {
        // From the demo, the way back to an idea already begun. From an idea, a new one.
        let isReturn = idea.isDemo && studio.hasOwnIdea
        return corner(isReturn ? "My idea" : "New idea", icon: isReturn ? "arrow.uturn.left" : "square.and.pencil", isShort: isShort) {
            isReturn ? studio.goBackToOwnIdea() : studio.newIdea()
        }
        .help(isReturn ? "Go back to your own idea" : "Start with an empty session. The microphone stays off until you turn it on.")
    }

    private func project(isShort: Bool) -> some View {
        corner(idea.project?.lastPathComponent ?? "Choose project", icon: "folder", isShort: isShort) { studio.chooseProject() }
            .help(idea.project.map { "The plan is for \($0.path)" } ?? "Choose the folder the plan is for")
            .disabled(idea.work != nil)
    }

    private func corner(_ title: String, icon: String, isShort: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8 * layout.unit) {
                Image(systemName: icon).accessibilityHidden(isShort ? false : true)
                if !isShort { Text(title.shortened(to: 18)).lineLimit(1).fixedSize() }
            }
            .font(layout.body(14, .medium)).padding(.horizontal, (isShort ? 11 : 15) * layout.unit).frame(height: 35 * layout.unit)
            .background(.white.opacity(isDark ? 0.06 : 0.34), in: Capsule()).overlay(Capsule().strokeBorder(tint.opacity(0.17))).contentShape(Capsule())
        }
        .buttonStyle(Plain()).contentShape(.focusEffect, Capsule()).accessibilityLabel(title)
    }
}

private extension String {
    /// A long name with its middle left out, since a folder's end often tells it from the next.
    func shortened(to most: Int) -> String { count <= most ? self : prefix(most / 2) + "…" + suffix(most - most / 2 - 1) }
}
