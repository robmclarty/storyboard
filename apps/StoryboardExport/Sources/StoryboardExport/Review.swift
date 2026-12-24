import Foundation

public struct Review: Codable, Equatable, Sendable {
    public var format: String
    public var project: Project
    public var source: Source
    public var constraints: [Constraint]
    public var frames: [Frame]
    public var gaps: [Gap]
}

public struct Project: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var goal: String
    public var budget: String
}

public struct Source: Codable, Equatable, Sendable {
    public var file: String
    public var sha256: String
}

public struct Constraint: Codable, Equatable, Sendable {
    public var id: String
    public var text: String
}

public struct Frame: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var decision: String
    public var proof: String
    public var gate: String
    public var fixed: Bool
    public var refs: [String]
}

public struct Gap: Codable, Equatable, Sendable {
    public var id: String
    public var from: String
    public var to: String
    public var delegate: String
    public var limits: String
    public var steps: [Step]
}

public struct Step: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
}

/// A review as bytes, laid out as `JSON.stringify(review, null, 2)` lays it out, with its fields in
/// the order above and a line break at the end. Runciter writes one the same way, so equal
/// reviews are equal files.
public func encode(_ review: Review) -> Data {
    Data((json(review, indent: "") + "\n").utf8)
}

private func json(_ value: Any, indent: String) -> String {
    let inner = indent + "  "
    func block(_ open: String, _ parts: [String], _ close: String) -> String {
        parts.isEmpty ? open + close : "\(open)\n\(inner)\(parts.joined(separator: ",\n\(inner)"))\n\(indent)\(close)"
    }
    switch value {
    case let flag as Bool: return "\(flag)"
    case let items as [Any]: return block("[", items.map { json($0, indent: inner) }, "]")
    case let text as String:
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: try! encoder.encode(text), as: UTF8.self)
    default: return block("{", Mirror(reflecting: value).children.map { "\"\($0.label!)\": \(json($0.value, indent: inner))" }, "}")
    }
}
