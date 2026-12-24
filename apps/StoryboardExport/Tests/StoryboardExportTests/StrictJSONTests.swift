import Foundation
import Testing
@testable import StoryboardExport

struct StrictJSONTests {
    private struct Entry: Codable {
        let name: String
    }

    private struct Document: Codable {
        let entries: [Entry]
    }

    @Test func repeatedKeysInSeparateObjectsAndQuotedPunctuationAreValid() throws {
        let data = Data(#"{"entries":[{"name":"\":,}\\["},{"na\u006de":"two"}]}"#.utf8)
        let value = try decodeStrict(Document.self, from: data)
        #expect(value.entries.map(\.name) == ["\":,}\\[", "two"])
    }

    @Test(arguments: [
        #"{"entries":[],"entries":[]}"#,
        #"{"entries":[{"name":"one","n\u0061me" : "two"}]}"#,
        #"{"entries":[],"ignored":{"x":0,"x":1}}"#,
        #"{"entries":[], }"#,
        #"{"entries":[{"name":"one"}, ]}"#,
        #"{"entries":[],"ignored":01}"#,
        #"{"entries":[]}"# + " {}",
        #"{"entries":["#
    ])
    func bothModesRejectInvalidJSON(_ text: String) {
        let data = Data(text.utf8)
        #expect(throws: Problem.self) { try decodeStrict(Document.self, from: data) }
        #expect(throws: Problem.self) { try decodePreview(Document.self, from: data) }
    }

    @Test(arguments: [
        #"{"entries":[],"extra":true}"#,
        #"{"entries":[{"name":"one"},{"name":"two","extra":null}]}"#
    ])
    func onlyPreviewAllowsUnknownFields(_ text: String) throws {
        let data = Data(text.utf8)
        _ = try decodePreview(Document.self, from: data)
        try expectProblem(data, code: "unknown-field", field: "extra")
    }

    @Test func reportsOffendingField() throws {
        try expectProblem(Data(#"{"entries":[{}]}"#.utf8), code: "missing-field", field: "name")
        try expectProblem(Data(#"{"entries":[{"name":3}]}"#.utf8), code: "invalid-field", field: "name")
        try expectProblem(Data(#"{"entries":[],"entries":[]}"#.utf8), code: "duplicate-field", field: "entries")
    }

    private func expectProblem(_ data: Data, code: String, field: String) throws {
        do {
            _ = try decodeStrict(Document.self, from: data)
            Issue.record("Expected a refusal")
        } catch let problem as Problem {
            #expect(problem.code == code)
            #expect(problem.message.contains(field))
        }
    }
}
