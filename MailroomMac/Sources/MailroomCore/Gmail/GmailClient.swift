import Foundation

/// Keeps under Gmail's 6,000 quota units per user per minute. Reading one full email costs 60.
actor Pacer {
    private var available: Double, last: Date
    private let capacity: Double, rate: Double
    private let now: @Sendable () -> Date, sleep: @Sendable (Double) async throws -> Void
    init(capacity: Double = 1200, rate: Double = 75, now: @escaping @Sendable () -> Date, sleep: @escaping @Sendable (Double) async throws -> Void) {
        self.capacity = capacity; self.rate = rate; available = capacity; last = now(); self.now = now; self.sleep = sleep
    }
    func take(_ cost: Double) async throws {
        let t = now(); available = min(capacity, available + max(0, t.timeIntervalSince(last)) * rate); last = t
        available -= cost
        if available < 0 { try await sleep(-available / rate) }
    }
}

/// Read-only Gmail. Only GET requests exist here, so nothing can be sent, changed or deleted. Never logs.
actor GmailClient {
    private static let api = "https://gmail.googleapis.com/gmail/v1/users/me/"
    private var grant: GoogleGrant
    private var access: String?, expires = Date.distantPast
    private var refreshing: Task<String, Error>?
    private let session: URLSession, sleep: @Sendable (Double) async throws -> Void, pacer: Pacer
    private let save: @Sendable (GoogleGrant) throws -> Void

    init(grant: GoogleGrant, access: String? = nil, session: URLSession, sleep: @escaping @Sendable (Double) async throws -> Void,
         pacer: Pacer, save: @escaping @Sendable (GoogleGrant) throws -> Void) {
        self.grant = grant; self.access = access; if access != nil { expires = Date().addingTimeInterval(600) }
        self.session = session; self.sleep = sleep; self.pacer = pacer; self.save = save
    }

    // MARK: Sign-in
    private static func form(_ url: String, _ fields: [(String, String)], _ session: URLSession) async throws -> (Int, [String: Any]) {
        var r = URLRequest(url: URL(string: url)!); r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        r.httpBody = Data(fields.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: safe)!)" }.joined(separator: "&").utf8)
        do {
            let (d, resp) = try await session.data(for: r)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:])
        } catch { if Task.isCancelled { throw CancellationError() }; throw GmailError.offline }
    }
    static func exchange(_ client: GoogleClient, _ request: SignInRequest, code: String, session: URLSession) async throws -> (grant: GoogleGrant, access: String) {
        var f = [("client_id", client.id), ("code", code), ("code_verifier", request.verifier), ("grant_type", "authorization_code"), ("redirect_uri", request.redirect)]
        if let s = client.secret { f.append(("client_secret", s)) }
        let (status, o) = try await form("https://oauth2.googleapis.com/token", f, session)
        guard status == 200 else { throw status >= 500 ? GmailError.offline : GmailError.rejected(status) }
        guard let access = o["access_token"] as? String, let refresh = o["refresh_token"] as? String else { throw GmailError.unreadable }
        guard (o["scope"] as? String ?? "").split(separator: " ").contains(Substring(SignInRequest.scope)) else {
            await revoke(refresh, session); throw GmailError.missingScope
        }
        return (GoogleGrant(client: client, refresh: refresh), access)
    }
    /// True when Google confirmed, including when the grant was already dead.
    @discardableResult
    static func revoke(_ token: String, _ session: URLSession) async -> Bool {
        guard let (status, o) = try? await form("https://oauth2.googleapis.com/revoke", [("token", token)], session) else { return false }
        return status == 200 || o["error"] as? String == "invalid_token"
    }
    private func token(force: Bool = false) async throws -> String {
        if !force, let access, expires > Date() { return access }
        if let refreshing { return try await refreshing.value }
        let t = Task { try await refresh() }
        refreshing = t; defer { refreshing = nil }
        return try await t.value
    }
    private func refresh() async throws -> String {
        var f = [("client_id", grant.client.id), ("refresh_token", grant.refresh), ("grant_type", "refresh_token")]
        if let s = grant.client.secret { f.append(("client_secret", s)) }
        let (status, o) = try await Self.form("https://oauth2.googleapis.com/token", f, session)
        if status == 400 || status == 401 { throw GmailError.signedOut }
        guard status == 200 else { throw status == 429 || status >= 500 ? GmailError.busy : GmailError.rejected(status) }
        guard let a = o["access_token"] as? String else { throw GmailError.unreadable }
        if let r = o["refresh_token"] as? String, r != grant.refresh { grant.refresh = r; try save(grant) }
        access = a; expires = Date().addingTimeInterval(((o["expires_in"] as? NSNumber)?.doubleValue ?? 600) - 60)
        return a
    }

    // MARK: Reading
    private func get(_ path: String, _ query: [(String, String)] = [], cost: Double) async throws -> [String: Any] {
        var c = URLComponents(string: Self.api + path)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        var renewed = false, attempt = 0
        while true {
            try Task.checkCancellation()
            try await pacer.take(cost)
            var r = URLRequest(url: c.url!)
            r.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization")
            let data: Data, resp: URLResponse
            do { (data, resp) = try await session.data(for: r) }
            catch {
                if Task.isCancelled { throw CancellationError() }
                attempt += 1; if attempt > 3 { throw GmailError.offline }
                try await sleep(pow(2, Double(attempt - 1))); continue
            }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            switch status {
            case 200: guard let o else { throw GmailError.unreadable }; return o
            case 401: if renewed { throw GmailError.signedOut }; renewed = true; _ = try await token(force: true); continue
            case 404: throw path.hasPrefix("history") ? GmailError.historyExpired : GmailError.gone
            case 403:
                let e = o?["error"] as? [String: Any]
                let reasons = Set((e?["errors"] as? [[String: Any]] ?? []).compactMap { $0["reason"] as? String } + (e?["details"] as? [[String: Any]] ?? []).compactMap { $0["reason"] as? String })
                if !reasons.isDisjoint(with: ["accessNotConfigured", "SERVICE_DISABLED"]) { throw GmailError.apiOff }
                if !reasons.isDisjoint(with: ["insufficientPermissions", "ACCESS_TOKEN_SCOPE_INSUFFICIENT"]) { throw GmailError.missingScope }
                guard reasons.contains(where: { $0.lowercased().contains("limit") || $0.lowercased().contains("quota") }) else { throw GmailError.rejected(403) }
                fallthrough
            case 429, 500...599:
                attempt += 1; if attempt > 4 { throw GmailError.busy }
                try await sleep(JevClient.retryDelay((resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After"), attempt: attempt))
            default: throw GmailError.rejected(status)
            }
        }
    }
    func profile() async throws -> (email: String, historyId: String) {
        let o = try await get("profile", cost: 1)
        guard let e = o["emailAddress"] as? String, let h = o["historyId"] as? String else { throw GmailError.unreadable }
        return (e, h)
    }
    /// Newest first.
    func list(unreadOnly: Bool, after: Date? = nil) async throws -> [String] {
        var ids: [String] = [], page: String?
        repeat {
            var q = [("maxResults", "500"), ("labelIds", "INBOX")]
            if unreadOnly { q.append(("labelIds", "UNREAD")) }
            if let after { q.append(("q", "after:\(Int(after.timeIntervalSince1970))")) }
            if let page { q.append(("pageToken", page)) }
            let o = try await get("messages", q, cost: 5)
            ids += (o["messages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            page = o["nextPageToken"] as? String
        } while page != nil
        return ids
    }
    func added(since cursor: String) async throws -> (ids: [String], cursor: String) {
        var ids: [String] = [], seen = Set<String>(), page: String?, latest = cursor
        repeat {
            var q = [("startHistoryId", cursor), ("historyTypes", "messageAdded"), ("labelId", "INBOX"), ("maxResults", "500")]
            if let page { q.append(("pageToken", page)) }
            let o = try await get("history", q, cost: 2)
            for h in o["history"] as? [[String: Any]] ?? [] { for a in h["messagesAdded"] as? [[String: Any]] ?? [] {
                if let id = (a["message"] as? [String: Any])?["id"] as? String, seen.insert(id).inserted { ids.append(id) }
            } }
            guard let h = o["historyId"] as? String else { throw GmailError.unreadable }
            latest = h; page = o["nextPageToken"] as? String
        } while page != nil
        return (ids, latest)
    }
    /// Nil when the email was deleted, moved out of the inbox, or left the inbox.
    func message(_ id: String) async throws -> Message? {
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { throw GmailError.unreadable }
        do {
            let o = try await get("messages/\(id)", [("format", "full")], cost: 60)
            guard let (m, labels) = MailParser.message(o), m.id == id else { throw GmailError.unreadable }
            return labels.contains("INBOX") && labels.isDisjoint(with: ["SPAM", "TRASH", "DRAFT"]) ? m : nil
        } catch GmailError.gone { return nil }
    }
    func messages(_ ids: [String]) async throws -> [Message] {
        try await withThrowingTaskGroup(of: Message?.self) { group in
            var left = ids[...], out: [Message] = []
            for _ in 0..<5 { if let id = left.popFirst() { group.addTask { try await self.message(id) } } }
            while let m = try await group.next() { if let m { out.append(m) }; if let id = left.popFirst() { group.addTask { try await self.message(id) } } }
            return out
        }
    }
    func revoke() async -> Bool { await Self.revoke(grant.refresh, session) }
}
