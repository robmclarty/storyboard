import AppKit
import StudioCore
import SwiftUI
import Testing
@testable import StudioUI

/// The app's own window and menus, worked with real key events and read the way VoiceOver reads them.
///
/// A real window can become visible even when the runner starts on a locked Mac.
@MainActor
final class Front {
    let studio: Studio
    let window = KeyWindow(isReference: false)

    /// It works as it does with the person's attention, wherever that really is.
    final class KeyWindow: StudioWindow {
        override func makeKeyAndOrderFront(_ sender: Any?) { if mayShow() { super.makeKeyAndOrderFront(sender) } }
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// The same, for the plain window that Settings opens in.
    final class KeyForm: NSWindow {
        override func makeKeyAndOrderFront(_ sender: Any?) { if mayShow() { super.makeKeyAndOrderFront(sender) } }
        override var isKeyWindow: Bool { true }
    }

    private static func mayShow() -> Bool {
        let isAllowed = ProcessInfo.processInfo.environment["RUN_GUI_TESTS"] == "1"
        if !isAllowed { Issue.record("Only opted-in tests may show a Studio window") }
        return isAllowed
    }

    init(_ studio: Studio, size: CGSize = CGSize(width: 1200, height: 820), still: RootView.Still? = nil) {
        self.studio = studio
        let app = NSApplication.shared
        app.mainMenu = Commands.menu(for: studio, over: { [weak window] in window })
        // SwiftUI keeps no accessibility tree until something asks for one.
        app.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface")
        window.onKey = { studio.press($0) }
        // The Mac's own pointer may be anywhere.
        window.ignoresMouseEvents = true
        // On a sleeping display an opening window's animation never ends, and holds a thread until it does.
        window.animationBehavior = .none
        window.setContentSize(size)
        window.fill(with: RootView(studio: studio, inset: StudioWindow.inset, still: still))
        window.makeKeyAndOrderFront(nil)
        settle()
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    /// Lets the window catch up with what changed.
    func settle(_ seconds: Double = 0.02) {
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + seconds)
        window.contentView?.layoutSubtreeIfNeeded()
    }

    // MARK: Keys

    @MainActor enum Key {
        case space, enter, escape, left, right, letter(Character)

        var code: UInt16 {
            switch self {
            case .space: 49
            case .enter: 36
            case .escape: 53
            case .left: 123
            case .right: 124
            case .letter: 0
            }
        }

        var characters: String {
            switch self {
            case .space: " "
            case .enter: "\r"
            case .escape: "\u{1b}"
            case .left: Commands.left
            case .right: Commands.right
            case .letter(let letter): String(letter)
            }
        }
    }

    static func event(_ key: Key, _ held: NSEvent.ModifierFlags = [], in window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: held, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: key.characters, charactersIgnoringModifiers: key.characters, isARepeat: false, keyCode: key.code
        )!
    }

    /// Presses a shortcut while `window` has the keyboard, and says whether one of the app's menus took it.
    static func choose(_ key: Key, _ held: NSEvent.ModifierFlags = .command, in window: NSWindow, of studio: Studio) -> Bool {
        Commands.menu(for: studio, over: { window }).performKeyEquivalent(with: event(key, held, in: window))
    }

    /// Presses a key as the app would get it: the menus have first go at a shortcut, and whatever has the keyboard gets the rest.
    func press(_ key: Key, _ held: NSEvent.ModifierFlags = []) {
        let event = Self.event(key, held, in: window)
        if held.contains(.command) {
            if !window.performKeyEquivalent(with: event) { NSApp.mainMenu?.performKeyEquivalent(with: event) }
        } else {
            window.sendEvent(event)
        }
        settle()
    }

    /// Types into whatever has the keyboard.
    func type(_ text: String) {
        for character in text { press(.letter(character)) }
    }

    /// The editor that's open, if it has the keyboard. One that's fading out doesn't count.
    var editor: EditorView? { (window.firstResponder as? EditorView).flatMap { $0.isEditable && $0.isLive() ? $0 : nil } }

    /// The field of a form that shows `text`.
    static func field(_ text: String, in view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        return (view as? NSTextField).flatMap { $0.stringValue == text ? $0 : nil } ?? view.subviews.lazy.compactMap { field(text, in: $0) }.first
    }

    // MARK: What's there

    /// The words that are there to read, in whatever scrolls them.
    var quote: NSScrollView? {
        func look(_ view: NSView?) -> NSScrollView? {
            guard let view else { return nil }
            if let scroll = view as? NSScrollView, scroll.documentView is QuoteView { return scroll }
            return view.subviews.lazy.compactMap(look).first
        }
        return look(window.contentView)
    }

    struct Element {
        let role: String, label: String, value: String
        /// From the window's top left, as much of it as shows.
        let frame: CGRect
        let isEnabled: Bool
        /// Uses it, as VoiceOver would.
        let press: @MainActor () -> Void
        var isButton: Bool { role == NSAccessibility.Role.button.rawValue }
    }

    /// Everything in the window with a name or a use, in the order VoiceOver reads it.
    var elements: [Element] { Self.elements(in: window) }

    static func elements(in window: NSWindow) -> [Element] {
        var found: [Element] = []
        let origin = window.contentRect(forFrameRect: window.frame)
        func look(_ element: AnyObject, _ depth: Int, _ seen: CGRect) {
            let role = (element.accessibilityRole?() as NSAccessibility.Role?)?.rawValue ?? ""
            // The system's own parts of a scroll bar aren't ours to name.
            guard depth < 24, role != NSAccessibility.Role.scrollBar.rawValue else { return }
            let label = (element.accessibilityLabel?() as String?) ?? ""
            let place = (element.accessibilityFrame?() as NSRect?) ?? .zero
            let frame = CGRect(x: place.minX - origin.minX, y: origin.maxY - place.maxY, width: place.width, height: place.height)
            if !label.isEmpty || !["AXGroup", "AXUnknown", ""].contains(role) {
                let value = (element.accessibilityValue?() as Any?).map { "\($0)" } ?? "", shown = frame.intersection(seen)
                found.append(Element(role: role, label: label, value: value, frame: shown.isNull ? .zero : shown, isEnabled: (element.isAccessibilityEnabled?() as Bool?) ?? true) { _ = element.accessibilityPerformPress?() })
            }
            let inside = role == NSAccessibility.Role.scrollArea.rawValue ? frame.intersection(seen) : seen
            for child in (element.accessibilityChildren?() as [Any]?) ?? [] { look(child as AnyObject, depth + 1, inside) }
        }
        if let content = window.contentView { look(content, 0, .infinite) }
        return found
    }

    func element(_ label: String) -> Element? { elements.first { $0.label == label } }
}
