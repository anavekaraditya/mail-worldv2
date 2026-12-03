import XCTest
@testable import MailroomCore

private final class Notes: Summarizer, @unchecked Sendable {
    let label = "Test", model: String, parallel = 2
    var lines: [String] = [], subjects: [String] = [], briefs = 0, refs: [Int] = [1, 99], fail: SummaryError?
    let lock = NSLock()
    init(model: String = "test") { self.model = model }
    func line(_ m: Message) async throws -> String {
        if let fail { throw fail }
        lock.withLock { lines.append(m.id) }; return "Line for \(m.subject)\n\u{0007}"
    }
    func brief(_ items: [BriefItem], person: Person) async throws -> [(text: String, refs: [Int])] {
        lock.withLock { briefs += 1 }
        XCTAssertTrue(items.allSatisfy { $0.line.hasPrefix("Line for") || $0.line == SecurityMail.note })
        lock.withLock { subjects += items.map(\.subject) }
        return [("Pay the bill by Friday.", refs), ("Made up.", [42]), ("", [1])]
    }
}

private final class API: URLProtocol {
    nonisolated(unsafe) static var reply: (Int, Any) = (200, [:])
    nonisolated(unsafe) static var seen: [(URLRequest, [String: Any]?)] = []
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        var body = Data()
        if let s = request.httpBodyStream { s.open(); var b = [UInt8](repeating: 0, count: 4096); while case let n = s.read(&b, maxLength: 4096), n > 0 { body.append(b, count: n) }; s.close() }
        Self.seen.append((request, try? JSONSerialization.jsonObject(with: body) as? [String: Any]))
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.reply.0, httpVersion: nil, headerFields: [:])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: Self.reply.1)); client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class SummaryTests: XCTestCase {
    private func demo(_ s: Summarizer) async throws -> OfficeModel {
        let o = try OfficeModel(store: Store()); await o.seedDemo(); o.setSummaries("test", s); return o
    }

    func testBriefPointsMustCiteRealEmails() async throws {
        let n = Notes(), o = try await demo(n), boss = o.manager
        await o.summarize(boss)
        let b = try XCTUnwrap(o.briefs[boss.id])
        XCTAssertEqual(b.points.map(\.text), ["Pay the bill by Friday."], "points without a valid source are dropped")
        XCTAssertEqual(b.points[0].sources, [o.briefMail(boss.id)[0].id])
        XCTAssertEqual(o.lines.count, o.mail(for: boss.id).count)
        XCTAssertFalse(o.lines.values.contains { $0.contains("\n") || $0.contains("\u{0007}") })
        XCTAssertNil(o.summaryIssue[boss.id])
    }
    func testUnreadComesFirstAndBriefIsReusedUntilMailChanges() async throws {
        let n = Notes(), o = try await demo(n), boss = o.manager
        let first = o.briefMail(boss.id)
        XCTAssertEqual(first.prefix { !$0.message.seen }.count, first.filter { !$0.message.seen }.count)
        await o.summarize(boss); await o.summarize(boss)
        XCTAssertEqual(n.briefs, 1); let read = n.lines.count
        await o.receive([DemoMail.message(10)]); await o.receive([Message(id: "new", threadId: "t", from: "Ann", subject: "Hello there", snippet: "hi")])
        if o.mail(for: boss.id).contains(where: { $0.id == "new" }) {
            XCTAssertFalse(o.briefIsCurrent(boss.id)); await o.summarize(boss)
            XCTAssertEqual(n.briefs, 2); XCTAssertEqual(n.lines.count, read + 1, "only the new email is read")
        }
    }
    func testSavedAcrossLaunchesAndRewrittenForAnotherModel() async throws {
        let store = try Store(), o = try OfficeModel(store: store); await o.seedDemo()
        o.setSummaries("test", Notes()); await o.summarize(o.manager)
        let again = try OfficeModel(store: store); again.setSummaries("test", Notes())
        XCTAssertEqual(again.lines, o.lines); XCTAssertTrue(again.briefIsCurrent(again.manager.id))
        again.setSummaries("test", Notes(model: "other"))
        XCTAssertTrue(again.lines.isEmpty); XCTAssertNil(again.briefs[again.manager.id])
    }
    func testSecurityMailIsNeverSentToTheSummariser() async throws {
        let n = Notes(), o = try await demo(n), boss = o.manager
        let reset = Message(id: "reset", threadId: "t", from: "Shop <help@shop.example>", subject: "Reset your password", snippet: "Click the link to choose a new password.")
        await o.receive([reset]); XCTAssertTrue(o.briefMail(boss.id).contains { $0.id == "reset" })
        await o.summarize(boss, force: true)
        XCTAssertFalse(n.lines.contains("reset")); XCTAssertFalse(n.subjects.contains("Reset your password"))
        XCTAssertEqual(o.lines["reset"], SecurityMail.note)
    }
    func testSecurityMailPatterns() {
        func m(_ subject: String, _ snippet: String = "") -> Message { Message(id: "x", threadId: "t", from: "a", subject: subject, snippet: snippet) }
        for s in ["Your verification code", "Your Slack code is 123-456", "Sign-in link for Notion", "Password reset requested",
                  "Reset your password", "Your one-time passcode", "Login code: 8812", "Your OTP for payment", "Two-factor authentication code"] {
            XCTAssertTrue(SecurityMail.matches(m(s)), s)
        }
        XCTAssertTrue(SecurityMail.matches(m("Action needed", "Enter this security code to continue: 5521")))
        for s in ["New sign-in detected", "Hotpot night on Friday", "Your order has shipped", "Code review for PR 12", "Invoice for October"] {
            XCTAssertFalse(SecurityMail.matches(m(s)), s)
        }
    }
    func testFailureIsShownAndNothingSaved() async throws {
        let n = Notes(); n.fail = .busy
        let o = try await demo(n); await o.summarize(o.manager)
        XCTAssertEqual(o.summaryIssue[o.manager.id], .busy); XCTAssertNil(o.briefs[o.manager.id]); XCTAssertNil(o.reading[o.manager.id])
    }
    func testOffDoesNothing() async throws {
        let o = try OfficeModel(store: Store()); await o.seedDemo(); o.setSummaries("off", nil)
        await o.summarize(o.manager); XCTAssertTrue(o.briefs.isEmpty)
    }
    func testEraseRemovesSummaries() async throws {
        let store = try Store(), o = try OfficeModel(store: store); await o.seedDemo(); o.setSummaries("t", Notes()); await o.summarize(o.manager)
        try store.eraseMail(); XCTAssertTrue(try store.summaries(model: "test").isEmpty); XCTAssertTrue(try store.briefs().isEmpty)
    }

    // MARK: Claude
    private func claude(_ key: String = "k") -> ClaudeSummarizer { ClaudeSummarizer(key: key, session: JevClient.privateSession([API.self]), sleep: { _ in }) }
    private func answer(_ json: Any, stop: String = "end_turn") -> [String: Any] {
        ["content": [["type": "text", "text": String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)]], "stop_reason": stop, "usage": ["input_tokens": 500, "output_tokens": 30]]
    }
    func testClaudeRequestShape() async throws {
        API.seen = []; API.reply = (200, answer(["summary": "Bill of $84.20 due Friday."]))
        var m = DemoMail.message(0); m.excerpt = String(repeating: "x", count: 9000)
        let got = try await claude("  k \n").line(m)
        XCTAssertEqual(got, "Bill of $84.20 due Friday.")
        let (r, b) = API.seen[0]
        XCTAssertEqual(r.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "k"); XCTAssertEqual(r.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertNil(r.value(forHTTPHeaderField: "anthropic-beta"))
        XCTAssertEqual(b?["model"] as? String, "claude-haiku-5-5"); XCTAssertNil(b?["fallbacks"])
        let oc = b?["output_config"] as? [String: Any]; XCTAssertEqual(oc?["effort"] as? String, "low")
        XCTAssertEqual((oc?["format"] as? [String: Any])?["type"] as? String, "json_schema")
        XCTAssertNil(b?["thinking"]); XCTAssertNil(b?["temperature"])
        let text = ((b?["messages"] as? [[String: Any]])?[0]["content"] as? String) ?? ""
        XCTAssertLessThan(text.count, 6300)
    }
    func testClaudeBriefAndErrors() async throws {
        API.reply = (200, answer(["points": [["text": "Reply to Rina.", "emails": [2]]]]))
        let p = try await claude().brief([BriefItem(from: "a", subject: "b", line: "c", date: Date(), needsReply: true, urgent: false)], person: Person(name: "M", category: "x"))
        XCTAssertEqual(p.first?.text, "Reply to Rina."); XCTAssertEqual(p.first?.refs, [2])
        for (reply, e) in [((200, answer(["summary": "x"], stop: "refusal")), SummaryError.declined), ((401, [:]), .badKey), ((529, [:]), .busy),
                           ((400, [:]), .rejected(400)), ((200, ["content": [["type": "text", "text": "not json"]], "stop_reason": "end_turn"]), .unreadable),
                           ((200, answer(["summary": "x"], stop: "max_tokens")), .unreadable)] as [((Int, Any), SummaryError)] {
            API.reply = reply
            do { _ = try await claude().line(DemoMail.message(0)); XCTFail("expected \(e)") } catch { XCTAssertEqual(error as? SummaryError, e) }
        }
        do { _ = try await claude("").line(DemoMail.message(0)); XCTFail() } catch { XCTAssertEqual(error as? SummaryError, .badKey) }
    }
    func testClaudeVerifySendsNoMail() async throws {
        API.seen = []; API.reply = (200, ["data": []])
        try await claude().verify()
        XCTAssertEqual(API.seen[0].0.url?.path, "/v1/models"); XCTAssertNil(API.seen[0].0.httpBody); XCTAssertNil(API.seen[0].1)
    }
    func testOnDeviceReportsWhyItIsUnavailable() {
        if let why = OnDevice.problem { XCTAssertFalse(why.isEmpty); XCTAssertNil(OnDevice.make()) } else { XCTAssertNotNil(OnDevice.make()) }
    }
}
