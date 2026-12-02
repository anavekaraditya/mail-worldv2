import XCTest
@testable import MailroomCore

private final class Server: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest, [String: Any]?) -> (Int, [String: String], Any))?
    nonisolated(unsafe) static var seen: [URLRequest] = []
    nonisolated(unsafe) static var active = 0
    nonisolated(unsafe) static var peak = 0
    static let lock = NSLock()
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody
        if body == nil, let s = request.httpBodyStream {
            s.open(); var d = Data(); var buf = [UInt8](repeating: 0, count: 4096)
            while case let n = s.read(&buf, maxLength: 4096), n > 0 { d.append(buf, count: n) }
            s.close(); body = d
        }
        Self.lock.withLock { Self.seen.append(request); Self.active += 1; Self.peak = max(Self.peak, Self.active) }
        let json = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let (code, headers, out) = Self.handler!(request, json)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { [self] in
            Self.lock.withLock { Self.active -= 1 }
            if code == 0 { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: headers)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: (out as? Data) ?? (try! JSONSerialization.data(withJSONObject: out)))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}
private final class Sleeps: @unchecked Sendable { var all: [Double] = []; let lock = NSLock(); func add(_ d: Double) { lock.withLock { all.append(d) } } }

@MainActor
final class JevTests: XCTestCase {
    private let fin = Person(id: "F", name: "Fin", category: "Payments", details: "bills", exclude: "refunds", slot: 1)
    private let cleo = Person(id: "C", name: "Cleo", category: "Scheduling", details: "meetings", slot: 2)
    private let sleeps = Sleeps()
    override func setUp() async throws { Server.seen = []; Server.active = 0; Server.peak = 0; sleeps.all = [] }
    private func client(_ key: String = "test-key") -> JevClient { JevClient(key: key, session: JevClient.privateSession([Server.self]), sleep: { [sleeps] in sleeps.add($0) }) }
    private func mail(_ n: Int = 0) -> Message { DemoMail.message(n) }
    private func reply(_ choice: String = "payments", conf: Double = 0.9, fits: Double = 0.95, probs: [String: Any]? = nil) -> [String: Any] {
        ["model": "jev-1.14.0", "usage": ["input_tokens": 100, "output_tokens": 5], "answers": [
            "person": ["type": "choice", "choice": choice, "confidence": conf, "probabilities": probs ?? ["payments": 0.9, "scheduling": 0.1]] as [String: Any],
            "fits_any": ["type": "noul", "noul": fits], "needs_reply": ["type": "noul", "noul": 0.2],
            "urgency": ["type": "score", "score": 1.5, "confidence": 0.5, "legend": ["0": "a"], "probabilities": ["0": 1.0]] as [String: Any]] as [String: Any]]
    }
    private func fails(_ e: JevError, _ body: () async throws -> Void) async { do { try await body(); XCTFail("expected \(e)") } catch { XCTAssertEqual(error as? JevError, e) } }
    private func either(_ body: [String: Any]?) -> Any { if body == nil { return ["models": [Any]()] }; return reply() }
    private func data(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: o) }
    private let opts = ["payments": "F", "scheduling": "C"]

    func testRequestShapeAndExcerptLimit() {
        var m = mail(); m.excerpt = String(repeating: "x", count: 5000)
        let boss = Person(id: "M", name: "Mara", category: "Manager", isManager: true)
        let (j, o) = JevClient.request(m, people: [boss, fin, cleo])
        XCTAssertEqual(j["model"] as? String, "jev-1.14.0"); XCTAssertEqual(o, opts)
        XCTAssertEqual(((j["state"] as! [String: Any])["body"] as! String).count, 2000)
        let q = j["questions"] as! [String: [String: Any]]
        XCTAssertEqual(Set(q.keys), ["person", "fits_any", "needs_reply", "urgency"])
        XCTAssertEqual(q["person"]!["type"] as? String, "choice")
        XCTAssertEqual((q["person"]!["criteria"] as! [String: [String: String]])["payments"]!["never_include"], "refunds")
        XCTAssertEqual((q["urgency"]!["criteria"] as! [String]).count, 4)
    }
    func testOptionNamesStayUnique() {
        var a = fin, b = fin; a.category = "A/B"; b.category = "a b"; b.id = "G"
        XCTAssertEqual(Set(JevClient.request(mail(), people: [a, b]).options.values), ["F", "G"])
        var emoji = fin; emoji.category = "🎉"; XCTAssertEqual(JevClient.request(mail(), people: [emoji]).options.count, 1)
    }
    func testSinglePersonSkipsChoice() throws {
        let (j, o) = JevClient.request(mail(), people: [fin])
        XCTAssertNil((j["questions"] as! [String: Any])["person"])
        var r = reply(fits: 0.8); var a = r["answers"] as! [String: Any]; a["person"] = nil; r["answers"] = a
        let v = try JevClient.parse(data(r), options: o); XCTAssertEqual(v.choice, "F"); XCTAssertEqual(v.confidence, 0.8)
    }
    func testParsesGoodAnswer() throws {
        let j = try JevClient.parse(data(reply()), options: opts)
        XCTAssertEqual(j.choice, "F"); XCTAssertEqual(j.probabilities["C"], 0.1); XCTAssertEqual(j.urgency, 1.5); XCTAssertEqual(j.tokens, 100)
    }
    func testUntrustworthyAnswersAreErrors() {
        var bad: [Any] = [reply("stranger"), reply(conf: 1.2), reply(fits: -0.1), reply(probs: ["payments": 0.9, "ghost": 0.1]), reply(probs: ["scheduling": 1.0]), ["answers": [:]], [1]]
        for k in ["person", "fits_any", "needs_reply", "urgency"] { var r = reply(); var a = r["answers"] as! [String: Any]; a[k] = nil; r["answers"] = a; bad.append(r) }
        var wrong = reply(); var a = wrong["answers"] as! [String: Any]; a["fits_any"] = ["type": "choice", "noul": 0.5] as [String: Any]; wrong["answers"] = a; bad.append(wrong)
        var bool = reply(); a = bool["answers"] as! [String: Any]; a["fits_any"] = ["type": "noul", "noul": true] as [String: Any]; bool["answers"] = a; bad.append(bool)
        for b in bad { XCTAssertThrowsError(try JevClient.parse(data(b), options: opts)) { XCTAssertEqual($0 as? JevError, .unreadable) } }
        XCTAssertThrowsError(try JevClient.parse(Data("<html>".utf8), options: opts))
    }
    func testSendsKeyOnlyToTypeSafe() async throws {
        Server.handler = { _, _ in (200, [:], self.reply()) }
        _ = try await client("  test-key\n").judge(mail(), people: [fin, cleo])
        let r = Server.seen[0]
        XCTAssertEqual(r.url?.absoluteString, "https://api.typesafe.ai/v1/systemone"); XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
    }
    func testVerifySendsNoMail() async throws {
        Server.handler = { _, body in XCTAssertNil(body); return (200, [:], ["models": []]) }
        try await client().verify()
        XCTAssertEqual(Server.seen[0].url?.path, "/v1/models"); XCTAssertEqual(Server.seen[0].httpMethod, "GET")
    }
    func testRetriesThenSucceeds() async throws {
        Server.handler = { _, _ in Server.seen.count < 3 ? (Server.seen.count == 1 ? 429 : 529, Server.seen.count == 1 ? ["Retry-After": "7"] : [:], [:]) : (200, [:], self.reply()) }
        _ = try await client().judge(mail(), people: [fin, cleo])
        XCTAssertEqual(sleeps.all, [7, 2])
    }
    func testErrorMapping() async {
        for (code, e, calls) in [(401, JevError.badKey, 1), (403, .badKey, 1), (429, .busy, 4), (529, .busy, 4), (422, .rejected(422), 1), (400, .rejected(400), 1), (0, .offline, 4), (302, .rejected(302), 1)] {
            Server.seen = []; Server.handler = { _, _ in (code, [:], [:]) }
            await fails(e) { _ = try await client().judge(mail(), people: [fin, cleo]) }
            XCTAssertEqual(Server.seen.count, calls, "status \(code)")
        }
        Server.seen = []; await fails(.noKey) { try await client(" ").verify() }; XCTAssertTrue(Server.seen.isEmpty)
    }
    func testRetryAfterFormats() {
        let now = Date(timeIntervalSince1970: 1_445_412_460)
        XCTAssertEqual(JevClient.retryDelay("Wed, 21 Oct 2015 07:28:00 GMT", attempt: 0, now: now), 20)
        XCTAssertEqual(JevClient.retryDelay("99999", attempt: 0), 60); XCTAssertEqual(JevClient.retryDelay("-4", attempt: 0), 0)
        XCTAssertEqual(JevClient.retryDelay("soon", attempt: 2), 4); XCTAssertEqual(JevClient.retryDelay(nil, attempt: 1), 2)
    }

    // MARK: Office with Jev
    private func office(_ secrets: SecretStore = MemorySecrets(), store: Store? = nil) throws -> OfficeModel {
        let c = client
        let o = try OfficeModel(store: store ?? Store(), secrets: secrets, makeClient: { c($0) })
        if o.workers.isEmpty { o.save(fin); o.save(cleo) }
        return o
    }
    private func connected() async throws -> OfficeModel {
        Server.handler = { _, b in (200, [:], self.either(b)) }
        let o = try office(); let e = await o.connectJev("test-key"); XCTAssertNil(e); return o
    }
    func testConnectStoresKeyOnlyWhenAccepted() async throws {
        let s = MemorySecrets(), o = try office(s)
        Server.handler = { _, _ in (401, [:], [:]) }
        let e = await o.connectJev("wrong"); XCTAssertNotNil(e); XCTAssertNil(try s.read("typesafe")); XCTAssertFalse(o.usesJev)
        Server.handler = { _, _ in (200, [:], ["models": []]) }
        let ok = await o.connectJev(" good \n"); XCTAssertNil(ok); XCTAssertEqual(try s.read("typesafe"), "good"); XCTAssertTrue(o.usesJev)
        let again = try office(s, store: o.store); XCTAssertFalse(again.usesJev); again.restoreJev(); XCTAssertTrue(again.usesJev)
        again.disconnectJev(); XCTAssertNil(try s.read("typesafe")); XCTAssertFalse(again.usesJev)
    }
    func testMissingKeyNeverFallsBackToKeywords() async throws {
        let o = try await connected()
        let again = try office(MemorySecrets(), store: o.store); again.restoreJev()
        XCTAssertEqual(again.sortIssue?.badKey, true); Server.seen = []
        await again.receive([mail()])
        XCTAssertEqual(again.waiting, 1); XCTAssertTrue(Server.seen.isEmpty); XCTAssertEqual(again.sortIssue?.badKey, true)
    }
    func testRealKeychainRoundTrip() throws {
        let k = Keychain(), name = "test-\(UUID().uuidString)"
        defer { try? k.remove(name) }
        XCTAssertNil(try k.read(name)); try k.write(name, "one"); try k.write(name, "two")
        XCTAssertEqual(try k.read(name), "two"); try k.remove(name); XCTAssertNil(try k.read(name)); try k.remove(name)
    }
    func testKeyNeverReachesDatabase() async throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"
        do { let o = try office(store: Store(path: path)); Server.handler = { _, _ in (200, [:], ["models": []]) }; _ = await o.connectJev("sk-super-secret-123") }
        for f in [path, path + "-wal"] { if let d = FileManager.default.contents(atPath: f) { XCTAssertNil(d.range(of: Data("sk-super-secret-123".utf8))) } }
    }
    func testSortsFourAtATimeAndCountsTokens() async throws {
        let o = try await connected()
        await o.receive((0..<20).map { mail($0) })
        XCTAssertEqual(o.waiting, 0); XCTAssertEqual(o.mail(for: "F").count, 20); XCTAssertEqual(o.tokens, 2000)
        XCTAssertLessThanOrEqual(Server.peak, 4); XCTAssertGreaterThan(Server.peak, 1)
    }
    func testBadKeyStopsBatchAndKeepsMail() async throws {
        let o = try await connected(); Server.seen = []
        Server.handler = { _, _ in (401, [:], [:]) }
        await o.receive((0..<50).map { mail($0) })
        XCTAssertEqual(o.waiting, 50); XCTAssertEqual(o.sortIssue?.badKey, true); XCTAssertLessThanOrEqual(Server.seen.count, 4)
        Server.handler = { _, b in (200, [:], self.either(b)) }
        _ = await o.connectJev("new"); await o.sortWaiting()
        XCTAssertEqual(o.waiting, 0); XCTAssertNil(o.sortIssue)
    }
    func testOutageRetriesByItself() async throws {
        let o = try await connected(); o.retryDelay = { _ in 0.05 }
        Server.handler = { _, _ in (0, [:], [:]) }
        await o.receive([mail()]); XCTAssertEqual(o.waiting, 1)
        Server.handler = { _, _ in (200, [:], self.reply()) }
        for _ in 0..<100 where o.waiting > 0 { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(o.waiting, 0)
    }
    func testOneBadEmailDoesNotBlockOthers() async throws {
        let o = try await connected(); o.retryDelay = { _ in 999 }
        Server.handler = { _, b in ((b?["state"] as? [String: Any])?["subject"] as? String)?.contains("boarding") == true ? (422, [:], [String: Any]()) : (200, [:], self.reply()) }
        await o.receive((0..<12).map { mail($0) })
        XCTAssertEqual(o.waiting, 1); XCTAssertNotNil(o.sortIssue)
        o.giveWaitingToManager(); XCTAssertEqual(o.waiting, 0); XCTAssertEqual(o.unsorted.count, 1)
    }
    func testThresholdsRebucketWithoutCallsAndPersist() async throws {
        let o = try await connected(); await o.receive([mail()]); Server.seen = []
        o.setThresholds(Thresholds(fitsAny: 0.5, confidence: 0.95)); XCTAssertEqual(o.unsorted.count, 1); XCTAssertEqual(o.suggestion(o.unsorted[0])?.id, "F")
        XCTAssertTrue(Server.seen.isEmpty); XCTAssertEqual(try office(store: o.store).thresholds.confidence, 0.95)
    }
    func testResortAllLeavesUserPlacements() async throws {
        let o = try await connected(); await o.receive([mail(0), mail(1)])
        o.move(o.letters[0], to: o.manager); let kept = o.letters[0].id
        Server.handler = { _, _ in (200, [:], self.reply("scheduling", probs: ["payments": 0.1, "scheduling": 0.9])) }
        await o.resortUnsorted(all: true)
        XCTAssertEqual(o.letters.first { $0.id == kept }?.assignment.personId, o.manager.id); XCTAssertEqual(o.mail(for: "C").count, 1)
    }
    func testTrialSavesNothingAndReportsFailure() async throws {
        let o = try await connected(); await o.receive([mail()]); let before = (o.people, o.letters)
        Server.handler = { _, _ in (200, [:], self.reply("travel", probs: ["travel": 1.0])) }
        let t = try await o.trial(Person(id: "O", name: "Otto", category: "Travel", details: "flights")).get()
        XCTAssertEqual(t.first?.person?.id, "O"); XCTAssertEqual(o.people, before.0); XCTAssertEqual(o.letters, before.1)
        Server.handler = { _, _ in (401, [:], [:]) }
        let f = await o.trial(fin); XCTAssertEqual(f, .failure(.badKey))
    }
    func testResetDemoKeepsConnection() async throws {
        let o = try await connected(); await o.resetDemo()
        XCTAssertTrue(o.usesJev); XCTAssertEqual(try o.store.state("jev"), "on")
    }
}
