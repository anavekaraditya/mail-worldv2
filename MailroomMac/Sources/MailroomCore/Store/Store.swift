import Foundation

/// Source of truth. The office only illustrates what is saved here.
public final class Store: @unchecked Sendable {
    private let db: Database

    public init(path: String = ":memory:") throws {
        db = try Database(path: path)
        try db.run("""
        CREATE TABLE IF NOT EXISTS person(id TEXT PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL, details TEXT NOT NULL,
          include TEXT NOT NULL, exclude TEXT NOT NULL, look TEXT NOT NULL, slot INTEGER NOT NULL UNIQUE, manager INTEGER NOT NULL)
        """)
        try db.run("""
        CREATE TABLE IF NOT EXISTS message(id TEXT PRIMARY KEY, thread TEXT NOT NULL, sender TEXT NOT NULL, recipient TEXT NOT NULL,
          subject TEXT NOT NULL, snippet TEXT NOT NULL, excerpt TEXT NOT NULL, date REAL NOT NULL, unsub INTEGER NOT NULL,
          seen INTEGER NOT NULL, done INTEGER NOT NULL)
        """)
        try db.run("""
        CREATE TABLE IF NOT EXISTS assignment(message TEXT PRIMARY KEY REFERENCES message(id) ON DELETE CASCADE,
          person TEXT NOT NULL REFERENCES person(id), source TEXT NOT NULL, judgment TEXT)
        """)
        // Mail from before the account was connected. It is not sent anywhere until the user says so.
        try db.run("CREATE TABLE IF NOT EXISTS held(message TEXT PRIMARY KEY REFERENCES message(id) ON DELETE CASCADE)")
        // Written by a summariser; kept so mail is read once, and rewritten if the summariser changes.
        try db.run("CREATE TABLE IF NOT EXISTS summary(message TEXT PRIMARY KEY REFERENCES message(id) ON DELETE CASCADE, text TEXT NOT NULL, model TEXT NOT NULL)")
        try db.run("CREATE TABLE IF NOT EXISTS brief(person TEXT PRIMARY KEY, json TEXT NOT NULL)")
        try db.run("CREATE TABLE IF NOT EXISTS state(key TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    // MARK: People
    public func people() throws -> [Person] {
        try db.run("SELECT * FROM person ORDER BY slot").map { r in
            Person(id: r.text("id"), name: r.text("name"), category: r.text("category"), details: r.text("details"),
                   include: r.text("include"), exclude: r.text("exclude"),
                   look: (try? JSONDecoder().decode(Look.self, from: Data(r.text("look").utf8))) ?? Look(),
                   slot: r.int("slot"), isManager: r.int("manager") == 1)
        }
    }

    public func manager() throws -> Person {
        if let found = try people().first(where: \.isManager) { return found }
        let mara = Person(name: "Mara", category: "Manager", details: "Holds anything that has no clear desk.",
                          look: Look(skin: 0xC98A64, hair: .bun, hairColor: 0x3A1A22, outfit: .cardigan, accent: 0xEFE9E4, accessory: .glasses),
                          slot: 0, isManager: true)
        try write(mara)
        return mara
    }

    /// Adds a person at the first free desk, or updates an existing one in place.
    @discardableResult
    public func save(_ person: Person) throws -> Person {
        try db.transaction {
            let all = try people()
            var p = person
            if let old = all.first(where: { $0.id == p.id }) { p.slot = old.slot; p.isManager = old.isManager }
            else {
                p.isManager = false
                let used = Set(all.map(\.slot))
                p.slot = (1...).first { !used.contains($0) }!
            }
            try write(p)
            return p
        }
    }

    private func write(_ p: Person) throws {
        let look = String(decoding: try JSONEncoder().encode(p.look), as: UTF8.self)
        try db.run("""
        INSERT INTO person VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, category=excluded.category,
          details=excluded.details, include=excluded.include, exclude=excluded.exclude, look=excluded.look
        """, [.text(p.id), .text(p.name), .text(p.category), .text(p.details), .text(p.include), .text(p.exclude),
              .text(look), .int(p.slot), .int(p.isManager ? 1 : 0)])
    }

    /// Their mail moves to the manager as unsorted, so nothing disappears with them.
    public func removePerson(_ id: String) throws {
        let boss = try manager()
        guard id != boss.id else { throw StoreError(description: "The manager cannot be removed.") }
        try db.transaction {
            try db.run("UPDATE assignment SET person=?, source='unsorted', judgment=NULL WHERE person=?", [.text(boss.id), .text(id)])
            try db.run("DELETE FROM person WHERE id=?", [.text(id)])
            try db.run("DELETE FROM brief WHERE person=?", [.text(id)])
        }
    }

    // MARK: Mail
    /// Returns only the messages that were new.
    @discardableResult
    public func insert(_ messages: [Message]) throws -> [Message] {
        try db.transaction { try insertRows(messages) }
    }

    /// Saves mail and the sync cursor together, so a crash can never skip messages.
    @discardableResult
    public func insert(_ messages: [Message], cursor: String) throws -> [Message] {
        try db.transaction {
            let fresh = try insertRows(messages)
            try setState("historyId", cursor)
            return fresh
        }
    }

    /// Saves mail, holding back anything older than the date given.
    public func admit(_ messages: [Message], holdBefore: Date?) throws -> (sortable: Int, held: Int) {
        try db.transaction {
            let fresh = try insertRows(messages)
            let old = fresh.filter { m in holdBefore.map { m.date < $0 } ?? false }
            for m in old { try db.run("INSERT OR IGNORE INTO held VALUES(?)", [.text(m.id)]) }
            return (fresh.count - old.count, old.count)
        }
    }
    public func atomically<T>(_ body: (Store) throws -> T) throws -> T { try db.transaction { try body(self) } }
    /// Keeps the order given and drops what is already saved.
    public func unknown(_ ids: [String]) throws -> [String] {
        let have = Set(try db.run("SELECT id FROM message").map { $0.text("id") })
        return ids.filter { !have.contains($0) }
    }
    private static let pending = "FROM message WHERE id NOT IN (SELECT message FROM assignment)"
    public func waitingCount() throws -> Int { try db.run("SELECT COUNT(*) n \(Self.pending) AND id NOT IN (SELECT message FROM held)").first?.int("n") ?? 0 }
    public func heldCount() throws -> Int { try db.run("SELECT COUNT(*) n \(Self.pending) AND id IN (SELECT message FROM held)").first?.int("n") ?? 0 }
    public func releaseHeld() throws { try db.run("DELETE FROM held") }
    public func giveHeld(to person: String) throws {
        try db.transaction {
            try db.run("INSERT OR IGNORE INTO assignment SELECT message, ?, 'unsorted', NULL FROM held", [.text(person)])
            try db.run("DELETE FROM held")
        }
    }
    public func assignment(_ id: String) throws -> Assignment? { try db.run("SELECT * FROM assignment WHERE message=?", [.text(id)]).first.map(placement) }
    /// Removes mail and account details but keeps the people. The freed space is wiped from disk.
    public func eraseMail() throws {
        try db.run("PRAGMA secure_delete = ON")
        try db.transaction {
            for t in ["assignment", "held", "summary", "brief", "message"] { try db.run("DELETE FROM \(t)") }
            try db.run("DELETE FROM state WHERE key LIKE 'gmail%' OR key='historyId'")
        }
        try db.run("VACUUM"); try db.run("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    private func insertRows(_ messages: [Message]) throws -> [Message] {
        try messages.filter { m in
            try !db.run("""
            INSERT INTO message VALUES(?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO NOTHING RETURNING id
            """, [.text(m.id), .text(m.threadId), .text(m.from), .text(m.to), .text(m.subject), .text(m.snippet), .text(m.excerpt),
                  .real(m.date.timeIntervalSince1970), .int(m.hasUnsubscribe ? 1 : 0), .int(m.seen ? 1 : 0), .int(m.done ? 1 : 0)]).isEmpty
        }
    }

    public func messages() throws -> [Message] { try db.run("SELECT * FROM message ORDER BY date DESC, id DESC").map(message) }

    /// Mail that has not been given a desk yet.
    public func waiting() throws -> [Message] {
        try db.run("SELECT * FROM message WHERE id NOT IN (SELECT message FROM assignment) AND id NOT IN (SELECT message FROM held) ORDER BY date DESC, id DESC").map(message)
    }

    public func message(_ id: String) throws -> Message? { try db.run("SELECT * FROM message WHERE id=?", [.text(id)]).first.map(message) }

    private func message(_ r: [String: Value]) -> Message {
        Message(id: r.text("id"), threadId: r.text("thread"), from: r.text("sender"), to: r.text("recipient"), subject: r.text("subject"),
                snippet: r.text("snippet"), excerpt: r.text("excerpt"), date: Date(timeIntervalSince1970: r.real("date")),
                hasUnsubscribe: r.int("unsub") == 1, seen: r.int("seen") == 1, done: r.int("done") == 1)
    }

    public func setSeen(_ id: String, _ on: Bool = true) throws { try db.run("UPDATE message SET seen=? WHERE id=?", [.int(on ? 1 : 0), .text(id)]) }
    public func setDone(_ id: String, _ on: Bool = true) throws { try db.run("UPDATE message SET done=? WHERE id=?", [.int(on ? 1 : 0), .text(id)]) }

    // MARK: Assignments
    public func assignments() throws -> [String: Assignment] {
        Dictionary(uniqueKeysWithValues: try db.run("SELECT * FROM assignment").map { ($0.text("message"), placement($0)) })
    }
    private func placement(_ r: [String: Value]) -> Assignment {
        let j = r.optional("judgment").flatMap { try? JSONDecoder().decode(Judgment.self, from: Data($0.utf8)) }
        return Assignment(messageId: r.text("message"), personId: r.text("person"), source: .init(rawValue: r.text("source")) ?? .unsorted, judgment: j)
    }

    /// Automatic results never overwrite a choice the user made, even if it landed mid-request.
    public func assign(_ a: Assignment) throws {
        let j: Value = try a.judgment.map { .text(String(decoding: try JSONEncoder().encode($0), as: UTF8.self)) } ?? .null
        try db.run("""
        INSERT INTO assignment VALUES(?,?,?,?) ON CONFLICT(message) DO UPDATE SET person=excluded.person, source=excluded.source,
          judgment=COALESCE(excluded.judgment, judgment) WHERE assignment.source <> 'user' OR excluded.source = 'user'
        """, [.text(a.messageId), .text(a.personId), .text(a.source.rawValue), j])
    }

    public func move(_ messageId: String, to personId: String) throws {
        try assign(Assignment(messageId: messageId, personId: personId, source: .user))
    }

    /// Puts back an exact earlier placement, for undo.
    public func restore(_ a: Assignment) throws {
        try db.run("UPDATE assignment SET person=?, source=? WHERE message=?", [.text(a.personId), .text(a.source.rawValue), .text(a.messageId)])
    }

    public func eraseAll() throws {
        try db.transaction { for t in ["assignment", "held", "summary", "brief", "message", "person", "state"] { try db.run("DELETE FROM \(t)") } }
    }

    /// Re-applies thresholds to saved judgments without calling Jev.
    public func rebucket(_ thresholds: Thresholds) throws {
        let boss = try manager(), everyone = try people()
        try db.transaction {
            for (id, old) in try assignments() where old.source != .user && old.judgment != nil {
                try assign(SortingRules.decide(messageId: id, judgment: old.judgment, existing: old, people: everyone,
                                               managerId: boss.id, thresholds: thresholds))
            }
        }
    }

    // MARK: Summaries
    public func summaries(model: String) throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try db.run("SELECT message, text FROM summary WHERE model=?", [.text(model)]).map { ($0.text("message"), $0.text("text")) })
    }
    public func setSummary(_ id: String, _ text: String, model: String) throws {
        try db.run("INSERT INTO summary VALUES(?,?,?) ON CONFLICT(message) DO UPDATE SET text=excluded.text, model=excluded.model", [.text(id), .text(text), .text(model)])
    }
    public func briefs() throws -> [String: Brief] {
        Dictionary(uniqueKeysWithValues: try db.run("SELECT * FROM brief").compactMap { r in
            (try? JSONDecoder().decode(Brief.self, from: Data(r.text("json").utf8))).map { (r.text("person"), $0) }
        })
    }
    public func setBrief(_ person: String, _ b: Brief) throws {
        try db.run("INSERT INTO brief VALUES(?,?) ON CONFLICT(person) DO UPDATE SET json=excluded.json", [.text(person), .text(String(decoding: try JSONEncoder().encode(b), as: UTF8.self))])
    }
    public func clearSummaries() throws { try db.transaction { try db.run("DELETE FROM summary"); try db.run("DELETE FROM brief") } }

    // MARK: State
    public func state(_ key: String) throws -> String? { try db.run("SELECT value FROM state WHERE key=?", [.text(key)]).first?.text("value") }
    public func setState(_ key: String, _ value: String) throws {
        try db.run("INSERT INTO state VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", [.text(key), .text(value)])
    }
}
