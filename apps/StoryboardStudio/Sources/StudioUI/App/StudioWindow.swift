import AppKit
import SwiftUI

/// The one window. The land runs to its edges, and the system's buttons sit in line with the header.
class StudioWindow: NSWindow {
    /// Keys nothing in the window took: Space, Escape and the arrows.
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// How tall the header is, which the window's buttons are centred in.
    var headerHeight = 72.0 { didSet { if headerHeight != oldValue { placeButtons() } } }
    /// Leaves the system's buttons out, as the reference drawings do.
    let isReference: Bool

    static let buttonsStart = 20.0
    /// Where the header's own things can begin.
    static let inset = 94.0

    init(isReference: Bool) {
        self.isReference = isReference
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 820), styleMask: isReference ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        title = "Storyboard Studio"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        appearance = NSAppearance(named: .darkAqua)
        // What shows for the moment before the first frame.
        backgroundColor = NSColor(srgbRed: 12 / 255, green: 27 / 255, blue: 42 / 255, alpha: 1)
        contentMinSize = NSSize(width: 720, height: 600)
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        collectionBehavior = [.fullScreenPrimary]
    }

    /// Fills the window, from inside a plain view: as the window's own content, SwiftUI would replace its smallest size with the least it can be squeezed into.
    func fill(with content: some View) {
        let host = NSHostingView(rootView: content), whole = NSView(frame: NSRect(origin: .zero, size: contentLayoutRect.size))
        host.sizingOptions = []
        host.frame = whole.bounds
        host.autoresizingMask = [.width, .height]
        whole.addSubview(host)
        contentView = whole
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if !onKey(event) { super.keyDown(with: event) }
    }

    /// The system puts its buttons back whenever it lays the title bar out, so this follows every time.
    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        placeButtons()
    }

    func placeButtons() {
        guard !isReference, !styleMask.contains(.fullScreen) else { return }
        let buttons = [.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
        guard let bar = buttons.first?.superview, let holder = bar.superview, let frameView = holder.superview else { return }
        let place = NSRect(x: 0, y: frameView.bounds.height - headerHeight, width: frameView.bounds.width, height: headerHeight)
        if holder.frame != place { holder.frame = place }
        for (index, button) in buttons.enumerated() {
            // What's drawn sits a little above the middle of the button's own frame.
            let at = NSPoint(x: Self.buttonsStart + Double(index) * 22, y: ((headerHeight - button.frame.height) / 2).rounded() - 2)
            if button.frame.origin != at { button.setFrameOrigin(at) }
        }
    }
}
