import AppKit
import StudioArt
import StudioCore
import SwiftUI

/// Where words are typed. It takes the keyboard as soon as it appears, with a passage selected when there's one to look at.
struct Editor: NSViewRepresentable {
    let text: String
    /// What to look at, and how many times it's been asked for.
    var selecting: Span?
    var looks = 0
    var placeholder = ""
    let look: Styled.Look
    let label: String
    /// Whether these are still the words being typed. An editor that's fading out isn't.
    let isLive: () -> Bool
    let onChange: (String) -> Void
    /// Escape.
    let onLeave: () -> Void

    func makeNSView(context: Context) -> NSScrollView {
        let view = EditorView(usingTextLayoutManager: false)
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.insertionPointColor = NSColor(Color.apricot)
        view.selectedTextAttributes = [.backgroundColor: NSColor(Color.apricot).withAlphaComponent(0.34)]
        view.textContainerInset = NSSize(width: 0, height: 4)
        view.textContainer?.lineFragmentPadding = 2
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.setAccessibilityLabel(label)
        view.delegate = view
        let scroll = NSScrollView()
        scroll.documentView = view
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        update(view, context)
        view.opening = selecting?.range ?? NSRange(location: text.utf16.count, length: 0)
        view.looks = looks
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? EditorView else { return }
        update(view, context)
        guard view.looks != looks else { return }
        view.looks = looks
        if let selecting { view.show(selecting.range) }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
        // Keys go back to the window, so Space means dictate again.
        if let view = scroll.documentView, let window = view.window, window.firstResponder === view { window.makeFirstResponder(nil) }
    }

    private func update(_ view: EditorView, _ context: Context) {
        view.isEditable = context.environment.isEnabled
        view.isLive = isLive
        view.onChange = onChange
        view.onLeave = onLeave
        view.placeholder = placeholder
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = look.alignment
        paragraph.lineSpacing = look.lineSpacing
        let attributes: [NSAttributedString.Key: Any] = [.font: Styled.font(look), .foregroundColor: look.color, .paragraphStyle: paragraph]
        let isRestyled = (view.typingAttributes[.font] as? NSFont) != Styled.font(look)
        if view.string != text || isRestyled {
            // Only a change from outside gets here: the person's own typing already matches.
            let selected = view.selectedRange()
            view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
            view.setSelectedRange(NSRange(location: min(selected.location, text.utf16.count), length: 0))
        }
        view.typingAttributes = attributes
    }
}

final class EditorView: NSTextView, NSTextViewDelegate {
    var isLive: () -> Bool = { true }
    var onChange: (String) -> Void = { _ in }
    var onLeave: () -> Void = {}
    var placeholder = "" { didSet { if placeholder != oldValue { needsDisplay = true } } }
    var opening: NSRange?
    var looks = 0

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, let range = opening else { return }
        opening = nil
        // After the layout pass this arrives in, so there's a size to scroll in.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window else { return }
            window.makeFirstResponder(self)
            show(range)
        }
    }

    /// Selects a passage and brings it into view.
    func show(_ range: NSRange) {
        guard NSMaxRange(range) <= string.utf16.count else { return }
        setSelectedRange(range)
        scrollRangeToVisible(range)
        if range.length > 0 { showFindIndicator(for: range) }
    }

    func textDidChange(_ notification: Notification) {
        if isLive() { onChange(string) }
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if isLive() { return super.keyDown(with: event) }
        // The screen has moved on, so the key is for whatever's there now.
        guard let window else { return }
        window.makeFirstResponder(nil)
        window.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) { onLeave() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        var attributes = typingAttributes
        attributes[.foregroundColor] = NSColor.white.withAlphaComponent(0.6)
        let inset = textContainerInset, padding = textContainer?.lineFragmentPadding ?? 0
        NSAttributedString(string: placeholder, attributes: attributes).draw(in: bounds.insetBy(dx: inset.width + padding, dy: inset.height))
    }
}
