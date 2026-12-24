import Foundation

func decodeStrict<T: Codable>(_ type: T.Type, from data: Data) throws -> T {
    guard data.count <= largestFile else { throw Problem("tooLarge", "The review is over 1 MB, the most Runciter reads.") }
    let input = try validatedJSON(data)
    let value = try decodeFields(type, from: data)
    // The review models use synthesized Codable with required fields. Re-encoding
    // shows exactly which fields the decoder consumed, including inside arrays.
    let known = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: .fragmentsAllowed)
    try rejectUnknownFields(input, known: known)
    return value
}

func decodePreview<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    _ = try validatedJSON(data)
    return try decodeFields(type, from: data)
}

private func decodeFields<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    do {
        return try JSONDecoder().decode(type, from: data)
    } catch DecodingError.keyNotFound(let key, _) {
        throw Problem("missing-field", "The required field \(key.stringValue) is missing.")
    } catch DecodingError.typeMismatch(_, let context),
            DecodingError.valueNotFound(_, let context),
            DecodingError.dataCorrupted(let context) {
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        if path.isEmpty { throw Problem("invalid-json", "The JSON has the wrong format.") }
        throw Problem("invalid-field", "The field \(path) has an invalid value.")
    }
}

private func rejectUnknownFields(_ input: Any, known: Any) throws {
    if let object = input as? [String: Any], let fields = known as? [String: Any] {
        for (key, value) in object.sorted(by: { $0.key < $1.key }) {
            guard let field = fields[key] else {
                throw Problem("unknown-field", "The field \(String(reflecting: key)) is unknown.")
            }
            try rejectUnknownFields(value, known: field)
        }
    } else if let items = input as? [Any], let fields = known as? [Any] {
        for (item, field) in zip(items, fields) {
            try rejectUnknownFields(item, known: field)
        }
    }
}

private func validatedJSON(_ data: Data) throws -> Any {
    // Reject other encodings so the byte scan sees the same punctuation as Foundation. A byte
    // order mark isn't JSON, though Foundation reads past one.
    guard !data.contains(0), !data.starts(with: [0xEF, 0xBB, 0xBF]), String(data: data, encoding: .utf8) != nil,
          let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
    else { throw Problem("invalid-json", "The input must be valid UTF-8 JSON.") }
    try checkPunctuation(Array(data))
    return json
}

// Foundation accepts trailing commas and collapses duplicate keys. With syntax
// already checked, only quoted strings followed by a colon can be keys.
private func checkPunctuation(_ bytes: [UInt8]) throws {
    var objects: [Set<String>] = []
    var index = 0
    while index < bytes.count {
        let start = index
        index += 1
        switch bytes[start] {
        case UInt8(ascii: "{"):
            objects.append([])
        case UInt8(ascii: "}"):
            _ = objects.popLast()
        case UInt8(ascii: ","):
            if let next = nextToken(bytes, from: index), next == UInt8(ascii: "}") || next == UInt8(ascii: "]") {
                throw Problem("invalid-json", "Remove the trailing comma from the JSON.")
            }
        case UInt8(ascii: "\""):
            index = try endOfString(bytes, from: index)
            guard nextToken(bytes, from: index) == UInt8(ascii: ":") else { continue }
            guard let key = try? JSONDecoder().decode(String.self, from: Data(bytes[start..<index])) else {
                throw Problem("invalid-json", "A JSON field name is invalid.")
            }
            guard !objects.isEmpty, objects[objects.count - 1].insert(key).inserted else {
                throw Problem("duplicate-field", "The field \(String(reflecting: key)) appears more than once.")
            }
        default:
            continue
        }
    }
}

private func nextToken(_ bytes: [UInt8], from index: Int) -> UInt8? {
    bytes[index...].first { ![9, 10, 13, 32].contains($0) }
}

private func endOfString(_ bytes: [UInt8], from start: Int) throws -> Int {
    var index = start
    while index < bytes.count {
        if bytes[index] == UInt8(ascii: "\"") { return index + 1 }
        index += bytes[index] == UInt8(ascii: "\\") ? 2 : 1
    }
    throw Problem("invalid-json", "A JSON string is missing its closing quote.")
}
