import Foundation
import MailroomCore

/// Stands in for TypeSafe in renders and self tests. Set `status` to simulate failures.
final class FakeJev: URLProtocol {
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var calls = 0
    static func client(_ key: String) -> JevClient { JevClient(key: key, session: JevClient.privateSession([FakeJev.self]), sleep: { _ in }) }
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        Self.calls += 1
        var body = Data()
        if let s = request.httpBodyStream { s.open(); var b = [UInt8](repeating: 0, count: 8192); while case let n = s.read(&b, maxLength: 8192), n > 0 { body.append(b, count: n) }; s.close() }
        let q = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["questions"] as? [String: [String: Any]]
        let names = ((q?["person"]?["criteria"] as? [String: Any]) ?? [:]).keys.sorted()
        var answers: [String: Any] = ["fits_any": ["type": "noul", "noul": 0.97] as [String: Any], "needs_reply": ["type": "noul", "noul": 0.8] as [String: Any], "urgency": ["type": "score", "score": 1.2] as [String: Any]]
        if let first = names.first { answers["person"] = ["type": "choice", "choice": first, "confidence": 0.93, "probabilities": Dictionary(uniqueKeysWithValues: names.map { ($0, $0 == first ? 0.95 : 0.01) })] as [String: Any] }
        let out: [String: Any] = request.httpMethod == "GET" ? ["models": [Any]()] : ["model": "jev-1.14.0", "answers": answers, "usage": ["input_tokens": 1300]]
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: out)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Stands in for a summariser in renders. Writes believable lines from the demo mail itself.
struct FakeSummarizer: Summarizer {
    let label = "On this Mac", model = "fake", parallel = 4
    func line(_ m: Message) async throws -> String { String(m.excerpt.split(separator: ".").first ?? "").trimmingCharacters(in: .whitespaces) + "." }
    func brief(_ items: [BriefItem], person: Person) async throws -> [(text: String, refs: [Int])] {
        let reply = items.enumerated().filter { $0.element.needsReply }.map { $0.offset + 1 }
        var out: [(String, [Int])] = []
        if !reply.isEmpty {
            let first = items[reply[0] - 1].from
            out.append((reply.count == 1 ? "\(first) is waiting on a reply." : "\(reply.count) people are waiting on a reply, including \(first).", reply))
        }
        out.append(("Security: a sign-in from a new device needs checking.", items.enumerated().filter { $0.element.subject.contains("sign-in") }.map { $0.offset + 1 }))
        out.append(("The rest is a newsletter and an order update, nothing due.", items.enumerated().filter { $0.element.subject.contains("roundup") || $0.element.subject.contains("Order") }.map { $0.offset + 1 }))
        return out
    }
}
