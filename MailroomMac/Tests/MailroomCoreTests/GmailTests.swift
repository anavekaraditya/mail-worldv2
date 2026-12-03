import XCTest
@testable import MailroomCore

/// A pretend Google. Holds an inbox and answers like the real API.
private final class Google: URLProtocol {
    struct S {
        var mail: [String: [String: Any]] = [:], order: [String] = [], added: [String] = []
        var cursor = "100", email = "me@example.com", expired = false
        var scope = SignInRequest.scope
        var fail: ((URLRequest) -> (Int, Any)?)?
        var seen: [URLRequest] = [], bodies: [String] = [], gets: [String: Int] = [:]
    }
    nonisolated(unsafe) static var s = S()
    static let lock = NSLock()
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        var body = Data()
        if let st = request.httpBodyStream { st.open(); var b = [UInt8](repeating: 0, count: 4096); while case let n = st.read(&b, maxLength: 4096), n > 0 { body.append(b, count: n) }; st.close() }
        let (code, out) = Self.lock.withLock { Self.answer(request, String(decoding: body, as: UTF8.self)) }
        if code == 0 { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: [:])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: out)); client?.urlProtocolDidFinishLoading(self)
    }
    static func answer(_ r: URLRequest, _ body: String) -> (Int, Any) {
        s.seen.append(r); s.bodies.append(body)
        if let f = s.fail?(r) { return f }
        let q = URLComponents(url: r.url!, resolvingAgainstBaseURL: false)!.queryItems ?? []
        func v(_ n: String) -> String? { q.first { $0.name == n }?.value }
        switch r.url!.path {
        case "/token": return body.contains("authorization_code") ? (200, ["access_token": "A", "refresh_token": "R", "scope": s.scope, "expires_in": 3600] as [String: Any]) : (200, ["access_token": "A2", "expires_in": 3600] as [String: Any])
        case "/revoke": return (200, [String: Any]())
        case "/gmail/v1/users/me/profile": return (200, ["emailAddress": s.email, "historyId": s.cursor])
        case "/gmail/v1/users/me/history":
            if s.expired { return (404, [String: Any]()) }
            let i = Int(v("pageToken") ?? "0")!, part = s.added.dropFirst(i).prefix(2)
            var o: [String: Any] = ["historyId": s.cursor, "history": part.map { ["messagesAdded": [["message": ["id": $0, "threadId": "t"]]]] }]
            if i + 2 < s.added.count { o["nextPageToken"] = "\(i + 2)" }
            return (200, o)
        case "/gmail/v1/users/me/messages":
            let unread = q.contains { $0.name == "labelIds" && $0.value == "UNREAD" }
            let all = s.order.filter { !unread || (s.mail[$0]?["labelIds"] as? [String] ?? []).contains("UNREAD") }
            let i = Int(v("pageToken") ?? "0")!
            var o: [String: Any] = ["messages": all.dropFirst(i).prefix(30).map { ["id": $0] }]
            if i + 30 < all.count { o["nextPageToken"] = "\(i + 30)" }
            return (200, o)
        default:
            let id = r.url!.lastPathComponent; s.gets[id, default: 0] += 1
            return s.mail[id].map { (200, $0) } ?? (404, [String: Any]())
        }
    }
    static func put(_ id: String, age: Double = 3600, labels: [String] = ["INBOX", "UNREAD"], body: String = "Hello there") {
        lock.withLock {
            s.mail[id] = ["id": id, "threadId": "a\(id)", "labelIds": labels, "snippet": "Tom &amp; Ann", "internalDate": String(Int((Date().timeIntervalSince1970 - age) * 1000)),
                "payload": ["mimeType": "text/plain", "headers": [["name": "From", "value": "Ann <ann@example.com>"], ["name": "Subject", "value": "Subject \(id)"]], "body": ["data": SignInRequest.base64url(Data(body.utf8))]] as [String: Any]]
            s.order.append(id)
        }
    }
}

private final class Clock: @unchecked Sendable {
    private let lock = NSLock(); private var t = Date(); private(set) var slept: [Double] = []
    var now: Date { lock.withLock { t } }
    func sleep(_ d: Double) { lock.withLock { t += d; slept.append(d) } }
}
private struct Counting: Sorter { let label = "Jev"; let log: Log
    final class Log: @unchecked Sendable { let lock = NSLock(); var ids: [String] = [] }
    func judge(_ m: Message, people: [Person]) async throws -> Judgment { log.lock.withLock { log.ids.append(m.id) }
        let p = people.first { !$0.isManager }!; return Judgment(probabilities: [p.id: 1], choice: p.id, confidence: 0.95, fitsAny: 0.95, needsReply: 0, urgency: 0, model: "x") } }

@MainActor
final class GmailTests: XCTestCase {
    private let clock = Clock(), secrets = MemorySecrets(), log = Counting.Log()
    private let google = GoogleClient(id: "abc.apps.googleusercontent.com", secret: "S")
    override func setUp() async throws { Google.s = Google.S() }
    private func office(_ store: Store? = nil) throws -> OfficeModel {
        let m = try OfficeModel(store: store ?? Store(), sorter: Counting(log: log), isDemo: false)
        if m.workers.isEmpty { m.save(Person(name: "Fin", category: "Payments", details: "bills")) }
        return m
    }
    private func sync(_ m: OfficeModel) -> GmailSync {
        let c = clock
        return GmailSync(model: m, secrets: secrets, session: JevClient.privateSession([Google.self]), sleep: { c.sleep($0) }, now: { c.now })
    }
    /// Plays the part of the browser.
    private func browser(_ change: @escaping @Sendable (String) -> String? = { "code=C&state=\($0)" }) -> @MainActor (URL) -> Void {
        { url in
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            func v(_ n: String) -> String { q.first { $0.name == n }!.value! }
            let back = v("redirect_uri"), s = v("state")
            Task.detached { if let a = change(s) { _ = try? await URLSession.shared.data(from: URL(string: back + "/?" + a)!) } }
        }
    }
    private func connect(_ g: GmailSync) async { let e = await g.signIn(google, timeout: 5, open: browser()); XCTAssertNil(e) }
    private func settle(_ m: OfficeModel) async { for _ in 0..<200 { if m.waiting == 0 && !m.sorting { break }; try? await Task.sleep(for: .milliseconds(10)) } }

    // MARK: Sign-in
    func testSignInRequestIsReadOnlyWithPKCE() {
        let r = SignInRequest(client: google, port: 5000), q = Dictionary(uniqueKeysWithValues: URLComponents(url: r.url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(r.url.host, "accounts.google.com"); XCTAssertEqual(q["scope"], "https://www.googleapis.com/auth/gmail.readonly")
        XCTAssertEqual(q["code_challenge_method"], "S256"); XCTAssertNotEqual(q["code_challenge"], r.verifier); XCTAssertEqual(r.verifier.count, 43)
        XCTAssertNil(q["client_secret"]); XCTAssertEqual(q["redirect_uri"], "http://127.0.0.1:5000")
        XCTAssertNotEqual(SignInRequest(client: google, port: 1).state, r.state)
    }
    func testClientFile() throws {
        func f(_ o: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: o) }
        let ok = try GoogleClient(file: f(["installed": ["client_id": "a.apps.googleusercontent.com", "client_secret": "s", "token_uri": "https://evil.example"]]))
        XCTAssertEqual(ok.secret, "s")
        for bad in [f(["web": ["client_id": "a.apps.googleusercontent.com"]]), f(["installed": ["client_id": "a.evil.example"]]), Data("x".utf8)] { XCTAssertThrowsError(try GoogleClient(file: bad)) }
    }
    func testLoopbackParsing() {
        func p(_ s: String) -> Result<String, GmailError>? { Loopback.parse(s, state: "S") }
        XCTAssertEqual(p("GET /?code=C&state=S HTTP/1.1"), .success("C")); XCTAssertEqual(p("GET /?error=access_denied&state=S HTTP/1.1"), .failure(.declined))
        for bad in ["GET /?code=C&state=X HTTP/1.1", "GET /?code=C HTTP/1.1", "POST /?code=C&state=S HTTP/1.1", "GET /other?code=C&state=S HTTP/1.1", "GET /?code=C&state=X&state=S HTTP/1.1", "GET /?state=S HTTP/1.1", "", "GET"] { XCTAssertNil(p(bad), bad) }
    }
    func testSignInStoresSecretsOnlyInKeychain() async throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"; defer { for x in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + x) } }
        let m = try office(Store(path: path)), g = sync(m); await connect(g)
        XCTAssertTrue(g.connected); XCTAssertEqual(g.account, "me@example.com"); XCTAssertTrue(try secrets.read("google")!.contains("\"R\""))
        let t = Google.s.bodies.first { $0.contains("authorization_code") }!
        XCTAssertTrue(t.contains("code_verifier=")); XCTAssertTrue(t.contains("client_secret=S"))
        for x in ["", "-wal"] { if let d = try? Data(contentsOf: URL(fileURLWithPath: path + x)) { XCTAssertNil(d.range(of: Data("googleusercontent".utf8))) } }
        XCTAssertTrue(Google.s.seen.allSatisfy { ["oauth2.googleapis.com", "gmail.googleapis.com"].contains($0.url!.host!) })
    }
    func testForgedReturnIsIgnored() async throws {
        let g = sync(try office())
        let e = await g.signIn(google, timeout: 0.6, open: browser { _ in "code=EVIL&state=wrong" })
        XCTAssertEqual(e, .timedOut); XCTAssertFalse(g.connected); XCTAssertTrue(Google.s.seen.isEmpty)
    }
    func testDeclinedAndCancelled() async throws {
        let g = sync(try office())
        let a = await g.signIn(google, timeout: 5, open: browser { "error=access_denied&state=\($0)" }); XCTAssertEqual(a, .declined)
        let b = await g.signIn(google, timeout: 5) { _ in g.cancelSignIn() }; XCTAssertEqual(b, .declined)
        XCTAssertEqual(g.phase, .off); XCTAssertNil(try secrets.read("google"))
    }
    func testUntickedPermissionIsRefusedAndRevoked() async throws {
        Google.s.scope = "openid"; let g = sync(try office())
        let e = await g.signIn(google, timeout: 5, open: browser()); XCTAssertEqual(e, .missingScope)
        XCTAssertFalse(g.connected); XCTAssertTrue(Google.s.seen.contains { $0.url!.path == "/revoke" })
    }
    func testAnotherAccountCannotMixIn() async throws {
        let g = sync(try office()); await connect(g); Google.s.email = "other@example.com"
        let e = await g.signIn(google, timeout: 5, open: browser())
        XCTAssertEqual(e, .otherAccount("me@example.com")); XCTAssertEqual(g.account, "me@example.com"); XCTAssertTrue(try secrets.read("google")!.contains("\"R\""))
    }

    // MARK: Sync
    func testBacklogIsHeldUntilApproved() async throws {
        for i in 0..<65 { Google.put("\(i)") }; Google.put("read", labels: ["INBOX"])
        let m = try office(), g = sync(m); await connect(g); await g.sync()
        XCTAssertEqual(g.phase, .idle); XCTAssertTrue(g.imported)
        XCTAssertEqual(m.held, 65); XCTAssertEqual(m.waiting, 0); XCTAssertTrue(log.ids.isEmpty, "nothing may leave before approval")
        await m.sortWaiting(); await m.resortUnsorted(all: true); XCTAssertTrue(log.ids.isEmpty)
        await m.sortHeld(); XCTAssertEqual(m.held, 0); XCTAssertEqual(log.ids.count, 65); XCTAssertEqual(m.letters.count, 65)
    }
    func testOneAnswerCoversTheWholeImport() async throws {
        for i in 0..<65 { Google.put("\(i)") }
        let m = try office(), g = sync(m); await connect(g)
        Google.s.fail = { $0.url!.lastPathComponent == "30" ? (0, [String: Any]()) : nil }
        await g.sync(); XCTAssertEqual(m.held, 20)
        await m.sortHeld(); XCTAssertEqual(log.ids.count, 20)
        Google.s.fail = nil; await g.sync(); await settle(m)
        XCTAssertTrue(g.imported); XCTAssertEqual(m.held, 0); XCTAssertEqual(log.ids.count, 65); XCTAssertEqual(m.letters.count, 65)
        _ = await g.disconnect(erase: true); XCTAssertNil(try m.store.state("gmailBacklog"))
    }
    func testManagerAnswerCoversTheWholeImport() async throws {
        for i in 0..<65 { Google.put("\(i)") }
        let m = try office(), g = sync(m); await connect(g)
        Google.s.fail = { $0.url!.lastPathComponent == "30" ? (0, [String: Any]()) : nil }
        await g.sync(); m.giveHeldToManager()
        Google.s.fail = nil; await g.sync()
        XCTAssertEqual(m.held, 0); XCTAssertEqual(m.mail(for: m.manager.id).count, 65); XCTAssertTrue(log.ids.isEmpty)
    }
    func testEachFirstPlacementFliesOnce() async throws {
        let m = try office(); var got: [String] = []
        let sub = m.landed.sink { got.append($0) }; defer { sub.cancel() }
        await m.receive([DemoMail.message(0), DemoMail.message(1)])
        XCTAssertEqual(got.count, 2); XCTAssertTrue(got.allSatisfy { m.person($0) != nil })
        await m.resortUnsorted(all: true); m.move(m.letters[0], to: m.manager); m.setThresholds(Thresholds(fitsAny: 0.9, confidence: 0.99))
        XCTAssertEqual(got.count, 2, "re-sorting and moving are not arrivals")
        try m.admit([DemoMail.message(2)], holdBefore: Date()); XCTAssertEqual(got.count, 2, "held mail has not arrived anywhere")
        m.giveHeldToManager(); XCTAssertEqual(got.count, 3); XCTAssertEqual(got.last, m.manager.id)
    }
    func testBacklogCanGoToManagerUnsent() async throws {
        Google.put("1"); let m = try office(), g = sync(m); await connect(g); await g.sync()
        m.giveHeldToManager(); XCTAssertEqual(m.mail(for: m.manager.id).count, 1); XCTAssertEqual(m.held, 0); XCTAssertTrue(log.ids.isEmpty)
    }
    func testNewMailIsSortedAndPagesFollowed() async throws {
        let m = try office(), g = sync(m); await connect(g); await g.sync()
        for i in 1...5 { Google.put("n\(i)", age: -5); Google.s.added.append("n\(i)") }; Google.s.added.append("deleted"); Google.s.cursor = "200"
        await g.sync(); await settle(m)
        XCTAssertEqual(m.letters.count, 5); XCTAssertEqual(try m.store.state("historyId"), "200"); XCTAssertEqual(m.held, 0)
        await g.sync(); await settle(m); XCTAssertEqual(log.ids.count, 5); XCTAssertEqual(Google.s.gets["n1"], 1)
    }
    func testOnlyInboxMailArrives() async throws {
        let m = try office(), g = sync(m); await connect(g); await g.sync()
        for (i, l) in [["SENT"], ["INBOX", "SPAM"], ["DRAFT"], ["INBOX", "TRASH"], ["INBOX"]].enumerated() { Google.put("x\(i)", age: -5, labels: l); Google.s.added.append("x\(i)") }
        await g.sync(); await settle(m); XCTAssertEqual(m.letters.map(\.id), ["x4"]); XCTAssertTrue(m.letters[0].message.seen)
    }
    func testCursorStaysWhenAFetchFails() async throws {
        let m = try office(), g = sync(m); await connect(g); await g.sync()
        for i in 0..<25 { Google.put("n\(i)", age: -5); Google.s.added.append("n\(i)") }; Google.s.cursor = "300"
        Google.s.fail = { $0.url!.lastPathComponent == "n24" ? (500, [String: Any]()) : nil }
        await g.sync(); XCTAssertEqual(g.phase, .failed(.busy)); XCTAssertEqual(try m.store.state("historyId"), "100")
        Google.s.fail = nil; await g.sync(); await settle(m)
        XCTAssertEqual(m.letters.count, 25); XCTAssertEqual(try m.store.state("historyId"), "300"); XCTAssertEqual(Google.s.gets["n0"], 1)
    }
    func testInterruptedImportResumes() async throws {
        for i in 0..<65 { Google.put("\(i)") }
        let store = try Store(), m = try office(store), g = sync(m); await connect(g)
        Google.s.fail = { $0.url!.lastPathComponent == "45" ? (0, [String: Any]()) : nil }
        await g.sync(); XCTAssertEqual(g.phase, .failed(.offline)); XCTAssertEqual(m.held, 40); XCTAssertFalse(g.imported)
        Google.s.fail = nil
        let again = sync(try office(store)); again.restore(); await again.sync()
        XCTAssertTrue(again.imported); XCTAssertEqual(again.model.held, 65); XCTAssertEqual(Google.s.gets["0"], 1)
        _ = await again.disconnect(erase: false)
    }
    func testExpiredHistoryRecoversWithoutLosingReadMail() async throws {
        let m = try office(), g = sync(m); await connect(g); await g.sync()
        Google.put("late", age: -5, labels: ["INBOX"]); Google.s.expired = true; Google.s.cursor = "900"
        await g.sync(); await settle(m)
        XCTAssertEqual(m.letters.map(\.id), ["late"]); XCTAssertEqual(try m.store.state("historyId"), "900")
        XCTAssertTrue(Google.s.seen.contains { $0.url!.query?.contains("after:") == true })
    }
    func testRateLimitRetriesAndPacing() async throws {
        for i in 0..<120 { Google.put("\(i)") }
        let n = Counting.Log(), m = try office(), g = sync(m); await connect(g)
        Google.s.fail = { r in n.lock.withLock { guard r.url!.lastPathComponent == "3", n.ids.isEmpty else { return nil }; n.ids.append("x")
            return (403, ["error": ["errors": [["reason": "userRateLimitExceeded"]]]]) } }
        let start = clock.now; await g.sync()
        XCTAssertEqual(g.phase, .idle); XCTAssertEqual(m.held, 120)
        XCTAssertGreaterThan(clock.now.timeIntervalSince(start), 60, "120 emails cost 7,200 units, more than Gmail's minute")
    }
    func testForbiddenReasons() async throws {
        for (reason, e) in [("accessNotConfigured", GmailError.apiOff), ("insufficientPermissions", .missingScope), ("other", .rejected(403))] {
            let g = sync(try office()); await connect(g)
            Google.s.fail = { $0.url!.path.hasSuffix("/history") ? (403, ["error": ["errors": [["reason": reason]]]]) : nil }
            await g.sync(); XCTAssertEqual(g.phase, .failed(e)); Google.s.fail = nil
        }
    }
    func testExpiredAccessIsRenewedOnce() async throws {
        let g = sync(try office()); await connect(g)
        Google.s.fail = { r in r.value(forHTTPHeaderField: "Authorization") == "Bearer A" ? (401, [String: Any]()) : nil }
        await g.sync(); XCTAssertEqual(g.phase, .idle); XCTAssertEqual(Google.s.bodies.filter { $0.contains("grant_type=refresh_token") }.count, 1)
    }
    func testExpiredSignInKeepsMailAndCanRenew() async throws {
        Google.put("1"); let m = try office(), g = sync(m); await connect(g); await g.sync()
        Google.s.fail = { r -> (Int, Any)? in
            if r.url!.path == "/token" { return (400, ["error": "invalid_grant"] as [String: Any]) }
            return r.url!.host == "gmail.googleapis.com" ? (401, [String: Any]()) : nil
        }
        await g.sync(); XCTAssertEqual(g.phase, .failed(.signedOut)); XCTAssertEqual(m.held, 1); XCTAssertEqual(g.savedClient(), google)
        Google.s.fail = nil; await connect(g); await g.sync(); XCTAssertEqual(g.phase, .idle); XCTAssertEqual(m.held, 1)
        _ = await g.disconnect(erase: false)
    }
    func testOnlyReadsFromGmail() async throws {
        Google.put("1"); let g = sync(try office()); await connect(g); await g.sync()
        XCTAssertTrue(Google.s.seen.filter { $0.url!.host == "gmail.googleapis.com" }.allSatisfy { $0.httpMethod == "GET" })
    }
    func testOddEmailDoesNotBlockTheRest() async throws {
        Google.put("1"); Google.put("2"); Google.s.mail["1"]!["payload"] = nil; Google.s.mail["1"]!["internalDate"] = nil
        let m = try office(), g = sync(m); await connect(g); await g.sync(); await settle(m); XCTAssertEqual(try m.store.messages().count, 2)
    }
    func testMailHeldWhenJevIsNotConnected() async throws {
        let m = try OfficeModel(store: Store(), isDemo: false); m.save(Person(name: "Fin", category: "Payments", details: "bills"))
        XCTAssertFalse(m.usesJev); await m.receive([DemoMail.message(0)])
        XCTAssertEqual(m.waiting, 1); XCTAssertTrue(m.letters.isEmpty, "real mail is never sorted by keywords"); XCTAssertEqual(m.sortIssue?.text, JevError.noKey.message)
        await m.seedDemo(); XCTAssertEqual(try m.store.messages().count, 1)
    }

    // MARK: Leaving
    func testDisconnectKeepsMailAndReconnectContinues() async throws {
        Google.put("1"); let m = try office(), g = sync(m); await connect(g); await g.sync()
        let ok = await g.disconnect(erase: false); XCTAssertTrue(ok)
        XCTAssertTrue(Google.s.bodies.contains("token=R")); XCTAssertNil(try secrets.read("google")); XCTAssertFalse(g.connected); XCTAssertEqual(m.held, 1)
        await connect(g); await g.sync(); XCTAssertEqual(m.held, 1); XCTAssertEqual(Google.s.gets["1"], 1)
    }
    func testEraseWipesMailFromDiskAndKeepsPeople() async throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"; defer { for x in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + x) } }
        for i in 0..<50 { Google.put("\(i)", body: "TOPSECRET\(i) " + String(repeating: "z", count: 3000)) }
        let m = try office(Store(path: path)), g = sync(m); await connect(g); await g.sync()
        m.giveHeldToManager(); XCTAssertEqual(m.letters.count, 50)
        _ = await g.disconnect(erase: true)
        XCTAssertTrue(m.letters.isEmpty); XCTAssertEqual(m.workers.count, 1); XCTAssertNil(g.account)
        for x in ["", "-wal"] { if let d = try? Data(contentsOf: URL(fileURLWithPath: path + x)) { XCTAssertNil(d.range(of: Data("TOPSECRET".utf8)), x); XCTAssertNil(d.range(of: Data("me@example.com".utf8)), x) } }
        Google.s.email = "other@example.com"; await connect(g); XCTAssertEqual(g.account, "other@example.com")
    }
    func testDisconnectOfflineStillForgetsSignIn() async throws {
        let g = sync(try office()); await connect(g); Google.s.fail = { _ in (0, [String: Any]()) }
        let ok = await g.disconnect(erase: false); XCTAssertFalse(ok); XCTAssertNil(try secrets.read("google"))
    }
    func testDisconnectDuringImportWritesNothingAfter() async throws {
        for i in 0..<200 { Google.put("\(i)") }
        let m = try office(), g = sync(m); await connect(g)
        let t = Task { await g.sync() }
        for _ in 0..<300 { if m.held > 0 { break }; try await Task.sleep(for: .milliseconds(5)) }
        _ = await g.disconnect(erase: true); await t.value
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(try m.store.messages().count, 0); XCTAssertEqual(m.held, 0); XCTAssertEqual(g.phase, .off)
    }
    func testAdoptCopiesPeopleOnce() async throws {
        let d = try OfficeModel(store: Store()); await d.seedDemo()
        let m = try OfficeModel(store: Store(), isDemo: false); try m.adopt(d)
        XCTAssertEqual(m.workers.map(\.name), d.workers.map(\.name)); XCTAssertTrue(m.letters.isEmpty)
        m.remove(m.workers[0]); let n = m.workers.count; try m.adopt(d); XCTAssertEqual(m.workers.count, n)
    }
    func testSameTimeMailKeepsOneOrder() async throws {
        // Four sorts run at once, so mail with equal dates lands in any order. The list must still match a fresh read.
        let when = Date(timeIntervalSince1970: 1_000)
        let m = try office(); try m.admit((0..<30).map { var x = DemoMail.message($0, date: when); x.id = "t\($0)"; return x }, holdBefore: Date())
        await m.sortHeld()
        XCTAssertEqual(m.letters.map(\.id), try OfficeModel(store: m.store, isDemo: false).letters.map(\.id))
        XCTAssertEqual(m.letters.map(\.id), m.letters.map(\.id).sorted(by: >))
    }
    func testWaitingCountsDownWhileSorting() async throws {
        let m = try office(); try m.admit((0..<40).map { var x = DemoMail.message($0, date: Date(timeIntervalSince1970: Double($0))); x.id = "w\($0)"; return x }, holdBefore: Date())
        var seen: [Int] = []; let watch = m.$waiting.sink { seen.append($0) }
        await m.sortHeld(); watch.cancel()
        let during = seen.drop { $0 != 40 }
        XCTAssertEqual(during.first, 40, "starts from the released older mail, not the stale count")
        XCTAssertEqual(Array(during), during.sorted(by: >), "only goes down"); XCTAssertEqual(seen.last, 0)
        XCTAssertGreaterThan(Set(during).count, 10, "shows progress, not just start and end")
    }
    func testLargeInboxSortsQuickly() async throws {
        let m = try office(); try m.admit((0..<3000).map { var x = DemoMail.message($0, date: Date(timeIntervalSince1970: Double($0))); x.id = "\($0)"; return x }, holdBefore: Date())
        let t = Date(); await m.sortHeld(); XCTAssertEqual(m.letters.count, 3000); XCTAssertEqual(m.letters, m.letters.sorted { $0.message.date > $1.message.date })
        XCTAssertEqual(m.waiting, 0); XCTAssertEqual(m.letters, try OfficeModel(store: m.store, isDemo: false).letters)
        print("sorted 3000 in", Date().timeIntervalSince(t)); XCTAssertLessThan(Date().timeIntervalSince(t), 20)
    }

    // MARK: Parsing
    private func part(_ type: String, _ s: Data, charset: String = "utf-8", name: String = "") -> [String: Any] {
        ["mimeType": type, "filename": name, "headers": [["name": "Content-Type", "value": "\(type); charset=\"\(charset)\""]], "body": ["data": SignInRequest.base64url(s)]] }
    private func parse(_ parts: [[String: Any]]) -> Message { MailParser.message(["id": "1", "threadId": "1", "internalDate": "0", "snippet": "s&#39;", "payload": ["mimeType": "multipart/mixed", "parts": parts] as [String: Any]])!.message }
    func testPrefersPlainTextAndSkipsAttachments() {
        let m = parse([part("text/plain", Data("attached".utf8), name: "a.txt"), ["mimeType": "multipart/alternative", "parts": [part("text/html", Data("<b>html</b>".utf8)), part("text/plain", Data("plain".utf8))]]])
        XCTAssertEqual(m.excerpt, "plain"); XCTAssertEqual(m.snippet, "s'")
    }
    func testHTMLBecomesText() {
        let h = "<head><title>T</title><style>p{color:red}</style></head><!-- hi > --><p title=\"a>b\">Hi&nbsp;&amp; bye</p><script>if(a<b){alert('</p>')}</script><div>1 &lt; 2 &#x20AC;</div><img src='https://tracker.example/x'>\u{200B}\u{AD}end"
        XCTAssertEqual(parse([part("text/html", Data(h.utf8))]).excerpt, "Hi & bye\n\n1 < 2 €\nend")
    }
    func testCharsets() {
        XCTAssertEqual(parse([part("text/plain", Data([0x63, 0x61, 0x66, 0xE9]), charset: "iso-8859-1")]).excerpt, "café")
        XCTAssertEqual(parse([part("text/plain", "日本".data(using: .iso2022JP)!, charset: "iso-2022-jp")]).excerpt, "日本")
        XCTAssertEqual(parse([part("text/plain", Data("café".utf8), charset: "iso-8859-1")]).excerpt, "café", "Gmail often hands over UTF-8 whatever the label says")
    }
    func testHostileInputStaysFast() {
        let t = Date()
        for h in [String(repeating: "<script", count: 60_000), String(repeating: "<", count: 400_000), "<a href=\"" + String(repeating: "x", count: 400_000), "<!--" + String(repeating: "-", count: 400_000), "<style>" + String(repeating: "<a ", count: 130_000), String(repeating: "&", count: 400_000)] { _ = parse([part("text/html", Data(h.utf8))]) }
        var deep: [String: Any] = part("text/plain", Data("x".utf8)); for _ in 0..<300 { deep = ["mimeType": "multipart/mixed", "parts": [deep]] }
        _ = parse([deep]); XCTAssertEqual(parse([]).excerpt, "s'")
        XCTAssertLessThan(Date().timeIntervalSince(t), 10)
    }
    func testSubjectsCannotHideControlCharacters() {
        let m = MailParser.message(["id": "1", "threadId": "1", "internalDate": "0", "payload": ["headers": [["name": "Subject", "value": "a\u{202E}b\r\nc"], ["name": "subject", "value": "second"]]]])!.message
        XCTAssertEqual(m.subject, "ab c")
    }
}
