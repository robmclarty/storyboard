import AppKit
import StudioCore
import SwiftUI

/// Words to read, select and copy, but never to change here.
///
/// In a scene, clicking a pinned phrase selects all of it. Dragging, or Shift with the arrow keys,
/// selects any passage. Without an `onSelect` the selection is the reader's own.
struct Quote: NSViewRepresentable {
    let text: NSAttributedString
    var phrases: [Span] = []
    var selection: Span?
    let width: Double
    let maxHeight: Double
    var label = "Your words"
    var onSelect: ((Span?) -> Void)?

    func makeNSView(context: Context) -> NSScrollView {
        let view = QuoteView(usingTextLayoutManager: false)
        view.textContainer?.replaceLayoutManager(TightLayoutManager())
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.selectedTextAttributes = [.backgroundColor: NSColor(Color.apricot).withAlphaComponent(0.26)]
        view.setAccessibilityLabel(label)
        view.delegate = view
        let scroll = FadingScrollView()
        scroll.documentView = view
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        update(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let view = scroll.documentView as? QuoteView { update(view) }
    }

    private func update(_ view: QuoteView) {
        view.phrases = phrases
        view.onSelect = onSelect
        view.setAccessibilityLabel(label)
        view.show(text, selection)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        guard let view = scroll.documentView as? NSTextView else { return nil }
        return CGSize(width: width, height: min(Self.height(of: view, width: width), maxHeight))
    }

    static func height(of view: NSTextView, width: Double) -> Double {
        guard let container = view.textContainer, let manager = view.layoutManager else { return 0 }
        container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        manager.ensureLayout(for: container)
        return ceil(manager.usedRect(for: container).height)
    }
}

/// Fades out at whichever edge has more past it.
final class FadingScrollView: NSScrollView {
    private let fade = CAGradientLayer()

    override func reflectScrolledClipView(_ view: NSClipView) {
        super.reflectScrolledClipView(view)
        showWhatsLeft()
    }

    override func layout() {
        super.layout()
        showWhatsLeft()
    }

    private func showWhatsLeft() {
        wantsLayer = true
        let seen = contentView.bounds, whole = documentView?.frame.height ?? 0, isLong = whole > seen.height + 4
        guard isLong, bounds.height > 0 else {
            layer?.mask = nil
            return
        }
        let edge = min(26 / bounds.height, 0.3), clear = CGColor(gray: 0, alpha: 0), solid = CGColor(gray: 0, alpha: 1)
        let isPastTop = seen.minY > 2, hasMore = seen.maxY < whole - 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.colors = [isPastTop ? clear : solid, solid, solid, hasMore ? clear : solid]
        fade.locations = [0, NSNumber(value: edge), NSNumber(value: 1 - edge), 1]
        // A flipped view's layer has its top at zero.
        fade.startPoint = CGPoint(x: 0.5, y: isFlipped ? 0 : 1)
        fade.endPoint = CGPoint(x: 0.5, y: isFlipped ? 1 : 0)
        layer?.mask = fade
        CATransaction.commit()
    }
}

/// Marks what's selected behind its own words, in rounded pieces. The system's way fills centred lines out to their edges.
final class TightLayoutManager: NSLayoutManager {
    /// The empty line after a closing newline adds no height, so a sheet ends at its last words.
    override func setExtraLineFragmentRect(_ rect: NSRect, usedRect: NSRect, textContainer: NSTextContainer) {
        super.setExtraLineFragmentRect(NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 0), usedRect: NSRect(origin: usedRect.origin, size: .zero), textContainer: textContainer)
    }

    override func fillBackgroundRectArray(_ rects: UnsafePointer<NSRect>, count: Int, forCharacterRange characters: NSRange, color: NSColor) {
        guard let container = textContainers.first, let view = container.textView else { return }
        let origin = MainActor.assumeIsolated { view.textContainerOrigin }, words = (textStorage?.string ?? "") as NSString
        color.setFill()
        enumerateLineFragments(forGlyphRange: glyphRange(forCharacterRange: characters, actualCharacterRange: nil)) { _, _, _, line, _ in
            var piece = NSIntersectionRange(self.characterRange(forGlyphRange: line, actualGlyphRange: nil), characters)
            // Neither the space a line breaks at nor the newline that ends it.
            while piece.length > 0, let last = Unicode.Scalar(words.character(at: NSMaxRange(piece) - 1)), last.properties.isWhitespace { piece.length -= 1 }
            guard piece.length > 0 else { return }
            let box = self.boundingRect(forGlyphRange: self.glyphRange(forCharacterRange: piece, actualCharacterRange: nil), in: container).offsetBy(dx: origin.x, dy: origin.y)
            let font = self.textStorage?.attribute(.font, at: piece.location, effectiveRange: nil) as? NSFont
            let height = min(font.map { $0.ascender - $0.descender + 3 } ?? box.height, box.height)
            NSBezierPath(roundedRect: NSRect(x: box.minX - 4, y: box.minY, width: box.width + 8, height: height), xRadius: 6, yRadius: 6).fill()
        }
    }
}

final class QuoteView: NSTextView, NSTextViewDelegate {
    var phrases: [Span] = []
    var onSelect: ((Span?) -> Void)?
    private var isShowing = false

    func show(_ text: NSAttributedString, _ selection: Span?) {
        isShowing = true
        defer { isShowing = false }
        if attributedString() != text {
            let isNew = string != text.string
            textStorage?.setAttributedString(text)
            // It's left at the end otherwise, and the view scrolls down to it.
            if isNew { setSelectedRange(NSRange(location: 0, length: 0)) }
        }
        guard onSelect != nil else { return }
        let range = selection?.range ?? NSRange(location: min(selectedRange().location, text.length), length: 0)
        if selectedRange() != range, NSMaxRange(range) <= text.length {
            setSelectedRange(range)
            if range.length > 0 { scrollRangeToVisible(range) }
        }
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        guard !isShowing else { return }
        let range = selectedRange()
        onSelect?(range.length > 0 ? Span(range) : nil)
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // A click, rather than a drag, picks the phrase under it.
        guard selectedRange().length == 0 else { return }
        let at = characterIndexForInsertion(at: convert(event.locationInWindow, from: nil))
        if let phrase = phrases.first(where: { $0.start <= at && at <= $0.end }) { setSelectedRange(phrase.range) }
    }

    override func keyDown(with event: NSEvent) {
        let isPlain = event.modifierFlags.intersection([.shift, .option, .control, .command]).isEmpty
        switch event.keyCode {
        case 48: event.modifierFlags.contains(.shift) ? window?.selectPreviousKeyView(nil) : window?.selectNextKeyView(nil)
        // A document is read with the keys that scroll it.
        case 49 where onSelect == nil: event.modifierFlags.contains(.shift) ? enclosingScrollView?.pageUp(nil) : enclosingScrollView?.pageDown(nil)
        case 125 where onSelect == nil && isPlain: enclosingScrollView?.scrollLineDown(nil)
        case 126 where onSelect == nil && isPlain: enclosingScrollView?.scrollLineUp(nil)
        // These belong to the scene. With Shift the arrows still select.
        case 49, 53, 123, 124: isPlain ? nextResponder?.keyDown(with: event) : super.keyDown(with: event)
        default: super.keyDown(with: event)
        }
    }
}
