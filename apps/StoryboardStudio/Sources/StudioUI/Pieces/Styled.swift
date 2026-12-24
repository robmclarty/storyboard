import AppKit
import StudioArt
import StudioCore
import SwiftUI

/// An answer's words with their pinned phrases in colour and bold, so they differ in weight as well as in hue.
enum Styled {
    struct Look: Equatable {
        var size: Double
        var isSerif = false
        var lineSpacing = 6.0
        var alignment = NSTextAlignment.center
        var color = NSColor.white
    }

    static func font(_ look: Look, isBold: Bool = false) -> NSFont {
        let weight: NSFont.Weight = isBold ? .bold : look.isSerif ? .medium : .regular
        let base = NSFont.systemFont(ofSize: look.size, weight: weight)
        guard look.isSerif, let serif = base.fontDescriptor.withDesign(.serif) else { return base }
        return NSFont(descriptor: serif, size: look.size) ?? base
    }

    /// `quiet` is words that may still change. `spoken` is the word being read aloud.
    static func text(_ text: String, highlights: [Highlight], look: Look, quiet: Span? = nil, spoken: Span? = nil) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = look.alignment
        paragraph.lineSpacing = look.lineSpacing
        // Doesn't leave one word alone on the last line.
        paragraph.lineBreakStrategy = .pushOut
        let styled = NSMutableAttributedString(string: text, attributes: [.font: font(look), .foregroundColor: look.color, .paragraphStyle: paragraph])
        let whole = Span(0, text.utf16.count)
        for highlight in highlights where whole.contains(highlight.span) {
            styled.addAttributes([.font: font(look, isBold: true), .foregroundColor: NSColor(Accent.light[highlight.tint % 3])], range: highlight.span.range)
        }
        if let quiet, whole.contains(quiet) { styled.addAttribute(.foregroundColor, value: look.color.withAlphaComponent(0.62), range: quiet.range) }
        if let spoken, whole.contains(spoken) {
            styled.addAttributes([.underlineStyle: NSUnderlineStyle.thick.rawValue, .underlineColor: NSColor(Color.apricot)], range: spoken.range)
        }
        return styled
    }

    /// The end of a long answer, from a word's start, and how far in it begins. It's all still in the editor.
    static func tail(of text: String, atMost limit: Int) -> (text: String, dropped: Int) {
        guard text.count > limit else { return (text, 0) }
        let end = text.suffix(limit - 11)
        let start = end.firstIndex(where: \.isWhitespace).map { end.index(after: $0) } ?? end.startIndex
        return (String(text[start...]), text[..<start].utf16.count)
    }
}

extension Styled {
    /// A plan as it will be written, character for character. Only its colours, weights and the height of its blank lines are added.
    static func document(_ text: String, size: Double) -> NSAttributedString {
        let plain = NSFont.monospacedSystemFont(ofSize: size, weight: .regular), strong = NSFont.monospacedSystemFont(ofSize: size, weight: .semibold)
        let step = ("0" as NSString).size(withAttributes: [.font: plain]).width
        let styled = NSMutableAttributedString(string: text, attributes: [.font: plain, .foregroundColor: NSColor.white])
        (text as NSString).enumerateSubstrings(in: NSRange(location: 0, length: styled.length), options: [.byParagraphs]) { line, _, range, _ in
            let line = line ?? "", paragraph = NSMutableParagraphStyle()
            if line.isEmpty {
                paragraph.minimumLineHeight = size * 0.81
                paragraph.maximumLineHeight = size * 0.81
            } else {
                paragraph.minimumLineHeight = size * 1.2
                paragraph.lineSpacing = size * 0.31
                // A wrapped item lines up under its own text.
                let indent = line.prefix { $0 == " " }.count
                paragraph.headIndent = step * Double(indent + (line.dropFirst(indent).hasPrefix("- ") ? 2 : 0))
            }
            styled.addAttribute(.paragraphStyle, value: paragraph, range: range)
            if line.hasPrefix("# ") {
                styled.addAttributes([.foregroundColor: NSColor(Color.apricot), .font: strong], range: range)
            } else if line.hasPrefix("#") {
                styled.addAttribute(.foregroundColor, value: NSColor(Color.lilac), range: range)
            }
        }
        return styled
    }

    /// The same words for SwiftUI's own text, where nothing has to be selected.
    static func words(_ text: String, highlights: [Highlight], font: Font, quiet: Span? = nil, dropped: Int = 0) -> AttributedString {
        var styled = AttributedString(text)
        styled.font = font
        func range(_ span: Span) -> Range<AttributedString.Index>? {
            span.start >= dropped ? Range(NSRange(location: span.start - dropped, length: span.length), in: styled) : nil
        }
        if let quiet, let range = range(Span(max(quiet.start, dropped), quiet.end - max(quiet.start, dropped))) { styled[range].foregroundColor = .white.opacity(0.62) }
        // A pinned phrase keeps its colour even while the words round it settle.
        for highlight in highlights {
            guard let range = range(highlight.span) else { continue }
            styled[range].foregroundColor = Accent.light[highlight.tint % 3]
            styled[range].font = font.bold()
        }
        return styled
    }
}
