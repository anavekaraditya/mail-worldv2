import Foundation
import Combine

/// What one desk shows. Always derived from saved data.
public struct DeskState: Equatable, Sendable {
    public var person: Person
    public var unseen: Int, open: Int
    public var urgent: Bool
    public init(person: Person, unseen: Int = 0, open: Int = 0, urgent: Bool = false) {
        self.person = person; self.unseen = unseen; self.open = open; self.urgent = urgent
    }
}

public struct Letter: Identifiable, Equatable, Sendable {
    public let message: Message, assignment: Assignment
    public var id: String { message.id }
}

public struct Notice: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case none, undo, resort }
    public var text: String
    public var action: Action
    let token = UUID()
}

public struct SortIssue: Equatable, Sendable {
    public let text: String
    let stops: Bool, retries: Bool
    public let badKey: Bool
    init(text: String, stops: Bool, retries: Bool, badKey: Bool) { self.text = text; self.stops = stops; self.retries = retries; self.badKey = badKey }
    init(_ e: Error) {
        let j = e as? JevError
        self.init(text: j?.message ?? "Some mail could not be sorted.", stops: j?.affectsEverything ?? false, retries: j != .badKey && j != .noKey, badKey: j == .badKey || j == .noKey)
    }
}

@MainActor
public final class OfficeModel: ObservableObject {
    public let store: Store
    @Published public private(set) var sorter: Sorter
    public let secrets: SecretStore
    /// Why sorting stopped. Mail stays safely waiting until it clears.
    @Published public private(set) var sortIssue: SortIssue?
    @Published public private(set) var thresholds = Thresholds()
    @Published public private(set) var tokens = 0
    private let makeClient: (String) -> JevClient
    private var erasing = false
    private var retry: Task<Void, Never>?
    private var retryCount = 0
    var retryDelay: (Int) -> Double = { min(60 * pow(2, Double($0)), 1800) }
    public let isDemo: Bool
    @Published public private(set) var people: [Person] = []
    @Published public private(set) var letters: [Letter] = []
    @Published public private(set) var waiting = 0
    /// Older mail that was imported but may not be sent to Jev yet.
    @Published public private(set) var held = 0
    @Published public private(set) var sorting = false
    @Published public private(set) var deliveries = 0
    @Published public var notice: Notice?
    @Published public var problem: String?
    @Published public var selected: String?
    /// One person id per email that just got its first desk. The room flies an envelope for each.
    public let landed = PassthroughSubject<String, Never>()
    private var undoStep: (() throws -> Void)?

    public init(store: Store, sorter: Sorter? = nil, isDemo: Bool = true, secrets: SecretStore = MemorySecrets(),
                makeClient: @escaping (String) -> JevClient = { JevClient(key: $0) }) throws {
        self.store = store; self.sorter = sorter ?? (isDemo ? DemoSorter() : JevSorter(makeClient(""))); self.isDemo = isDemo; self.secrets = secrets; self.makeClient = makeClient
        tokens = Int(try store.state("tokens") ?? "") ?? 0
        let t = Thresholds()
        thresholds = Thresholds(fitsAny: Double(try store.state("fitsAny") ?? "") ?? t.fitsAny, confidence: Double(try store.state("confidence") ?? "") ?? t.confidence)
        _ = try store.manager()
        try reload()
    }

    public var manager: Person { people.first(where: \.isManager)! }
    public var workers: [Person] { people.filter { !$0.isManager } }
    public var unsorted: [Letter] { letters.filter { $0.assignment.source == .unsorted && !$0.message.done } }
    public func mail(for id: String) -> [Letter] { letters.filter { $0.assignment.personId == id } }
    public func person(_ id: String?) -> Person? { people.first { $0.id == id } }

    public var desks: [DeskState] {
        let byPerson = Dictionary(grouping: letters.filter { !$0.message.done }, by: \.assignment.personId)
        return people.map { p in
            let mine = byPerson[p.id] ?? [], fresh = mine.filter { !$0.message.seen }
            return DeskState(person: p, unseen: fresh.count, open: mine.count, urgent: fresh.contains { ($0.assignment.judgment?.urgency ?? 0) >= 2.5 })
        }
    }

    /// Jev's best guess for a letter it was not sure enough to file.
    public func suggestion(_ l: Letter) -> Person? {
        guard l.assignment.source == .unsorted, let j = l.assignment.judgment, j.fitsAny >= 0.5 else { return nil }
        return workers.first { $0.id == j.choice }
    }

    public func reload() throws {
        people = try store.people()
        let a = try store.assignments()
        letters = try store.messages().compactMap { m in a[m.id].map { Letter(message: m, assignment: $0) } }
        waiting = try store.waitingCount(); held = try store.heldCount()
        if let s = selected, person(s) == nil { selected = nil }
    }

    private func attempt(_ body: () throws -> Void) {
        do { try body(); try reload() } catch { problem = "That change could not be saved. \(error)" }
    }

    // MARK: People
    public enum Invalid: String, Error { case name = "Give them a name.", category = "Choose the mail they handle.", details = "Describe the mail they handle.", taken = "Someone already handles that kind of mail." }

    public func validate(_ p: Person) -> Invalid? {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if blank(p.name) { return .name }
        if p.isManager { return nil }
        if blank(p.category) { return .category }
        if blank(p.details) { return .details }
        let key = p.category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return workers.contains { $0.id != p.id && $0.category.lowercased() == key } ? .taken : nil
    }

    @discardableResult
    public func save(_ draft: Person) -> Bool {
        if validate(draft) != nil { return false }
        var p = draft
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        p.category = p.category.trimmingCharacters(in: .whitespacesAndNewlines)
        let old = person(p.id)
        do { try store.save(p); try reload() } catch { problem = "\(p.name) could not be saved. \(error)"; return false }
        selected = p.id
        undoStep = nil
        let rules = old.map { $0.category != p.category || $0.details != p.details || $0.include != p.include || $0.exclude != p.exclude } ?? true
        let n = unsorted.count
        if rules && !p.isManager && n > 0 {
            notice = Notice(text: "\(p.name) is at their desk. Check \(n) unsorted \(n == 1 ? "email" : "emails") again?", action: .resort)
        } else { notice = Notice(text: old == nil ? "\(p.name) joined the office." : "Changes to \(p.name) saved.", action: .none) }
        return true
    }

    public func remove(_ p: Person) {
        let n = mail(for: p.id).count
        do { try store.removePerson(p.id); try reload() } catch { problem = "\(p.name) could not be removed. \(error)"; return }
        undoStep = nil
        notice = n == 0 ? Notice(text: "\(p.name) left the office.", action: .none)
            : Notice(text: "\(p.name) left. \(n) \(n == 1 ? "email is" : "emails are") with \(manager.name).", action: workers.isEmpty ? .none : .resort)
    }

    // MARK: Mail
    public func move(_ l: Letter, to p: Person) {
        let before = l.assignment
        do { try store.move(l.id, to: p.id); try reload() } catch { problem = "That email could not be moved. \(error)"; return }
        undoStep = { [store] in try store.restore(before) }
        notice = Notice(text: "Moved to \(p.name).", action: .undo)
    }

    public func setDone(_ l: Letter, _ on: Bool) {
        let before = l.message.done
        do { try store.setDone(l.id, on); try reload() } catch { problem = "That email could not be updated. \(error)"; return }
        undoStep = { [store] in try store.setDone(l.id, before) }
        notice = Notice(text: on ? "Marked done." : "Back on the desk.", action: .undo)
    }

    /// Many at once, undone as one step.
    public func setDone(_ ls: [Letter], _ on: Bool) {
        guard !ls.isEmpty else { return }
        let before = ls.map { ($0.id, $0.message.done) }
        do { try store.atomically { s in for l in ls { try s.setDone(l.id, on) } }; try reload() } catch { problem = "Those emails could not be updated. \(error)"; return }
        undoStep = { [store] in try store.atomically { s in for (id, d) in before { try s.setDone(id, d) } } }
        notice = Notice(text: "\(ls.count) \(ls.count == 1 ? "email" : "emails") marked done.", action: .undo)
    }
    public func move(_ ls: [Letter], to p: Person) {
        guard !ls.isEmpty else { return }
        let before = ls.map(\.assignment)
        do { try store.atomically { s in for l in ls { try s.move(l.id, to: p.id) } }; try reload() } catch { problem = "Those emails could not be moved. \(error)"; return }
        undoStep = { [store] in try store.atomically { s in for a in before { try s.restore(a) } } }
        notice = Notice(text: "\(ls.count) moved to \(p.name).", action: .undo)
    }

    public func markSeen(_ ids: [String]) { attempt { try store.atomically { s in for id in ids { try s.setSeen(id) } } } }

    public func undo() {
        guard let step = undoStep else { return }
        undoStep = nil; notice = nil
        attempt(step)
    }

    // MARK: Sorting
    /// Saves first, then sorts. Anything that fails stays waiting and is retried next time.
    public func receive(_ messages: [Message]) async {
        do { let fresh = try store.insert(messages); try reload(); if !fresh.isEmpty { deliveries += 1 } }
        catch { problem = "New mail could not be saved. \(error)"; return }
        await sortWaiting()
    }

    /// Saves mail from Gmail. Only new mail is sorted; older mail waits for the user's go-ahead.
    func admit(_ messages: [Message], holdBefore: Date?) throws {
        var n = try store.admit(messages, holdBefore: holdBefore)
        // The user already answered for the backlog, so later import batches follow that answer.
        switch try store.state(Self.backlogKey) {
        case "sort"?: try store.releaseHeld(); n.sortable += n.held
        case "manager"?: try store.giveHeld(to: manager.id); for _ in 0..<n.held { landed.send(manager.id) }; if n.held > 0 { try reload() }
        default: break
        }
        waiting = try store.waitingCount(); held = try store.heldCount()
        if n.sortable > 0 { deliveries += 1; Task { await sortWaiting() } }
    }
    /// Cleared with the rest of the account when mail is erased.
    static let backlogKey = "gmailBacklog"
    /// The user agreed to send the older mail to Jev, including what is still being imported.
    public func sortHeld() async { attempt { try store.setState(Self.backlogKey, "sort"); try store.releaseHeld() }; await sortWaiting() }
    public func giveHeldToManager() { attempt { try store.setState(Self.backlogKey, "manager"); let n = try store.heldCount(); try store.giveHeld(to: manager.id); for _ in 0..<n { landed.send(manager.id) } } }
    /// About 1,300 tokens an email, from a published example. The real bill is TypeSafe's.
    public var heldCost: Double { Double(held) * 1300 / 1_000_000 * JevClient.dollarsPerMillionTokens }

    func eraseMail() async {
        erasing = true; defer { erasing = false }
        retry?.cancel(); retry = nil
        while sorting { try? await Task.sleep(for: .milliseconds(20)) }
        selected = nil; notice = nil; sortIssue = nil; undoStep = nil
        attempt { try store.eraseMail() }
        lines = [:]; briefs = [:]
    }
    /// Starts a real office with the people already designed in the demo.
    public func adopt(_ other: OfficeModel) throws {
        guard workers.isEmpty, letters.isEmpty, try store.state("adopted") == nil else { return }
        var boss = manager; boss.name = other.manager.name; boss.look = other.manager.look
        try store.save(boss)
        for p in other.workers { try store.save(p) }
        for k in ["jev", "fitsAny", "confidence"] { if let v = try other.store.state(k) { try store.setState(k, v) } }
        thresholds = other.thresholds
        try store.setState("adopted", "yes")
        try reload()
    }

    public func sortWaiting() async {
        guard !sorting, !erasing else { return }
        retry?.cancel(); retry = nil
        sorting = true; sortIssue = nil
        if let n = try? store.waitingCount() { waiting = n }
        // Mail that arrives while we work is picked up by the next pass.
        var failed: Set<String> = []
        while !erasing, sortIssue?.stops != true, let batch = try? store.waiting().filter({ !failed.contains($0.id) }), !batch.isEmpty {
            failed.formUnion(await sort(batch))
        }
        finishSorting()
    }

    /// Re-checks mail. `all` includes mail already on a desk, but never anything the user placed.
    public func resortUnsorted(all: Bool = false) async {
        guard !sorting else { return }
        let targets = all ? letters.filter { $0.assignment.source != .user } : unsorted
        sorting = true; notice = nil; sortIssue = nil
        let before = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.assignment.personId) })
        let failed = await sort(targets.map(\.message))
        finishSorting()
        let moved = letters.filter { l in before[l.id].map { $0 != l.assignment.personId } ?? false }.count
        notice = Notice(text: !failed.isEmpty ? "\(failed.count) could not be checked and stayed where they were."
            : moved == 0 ? "No new matches found." : all ? "\(moved) of \(targets.count) moved to a different desk." : "\(moved) of \(targets.count) found a desk.", action: .none)
    }

    private func finishSorting() {
        sorting = false
        if let n = try? store.waitingCount() { waiting = n }
        // Nothing the app can do about a bad key, so only outages are retried.
        guard let issue = sortIssue, issue.retries, waiting > 0 else { retryCount = 0; return }
        let wait = retryDelay(retryCount); retryCount += 1
        retry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            if !Task.isCancelled { self?.retry = nil; await self?.sortWaiting() }
        }
    }

    /// Up to four at a time. Returns the ids that were not sorted.
    private func sort(_ messages: [Message]) async -> Set<String> {
        let sorter = self.sorter, roster = people, call = !workers.isEmpty
        // Security mail is placed with the manager without asking a sorter that would send it away.
        let hold = { (m: Message) in sorter.sendsMail && SecurityMail.matches(m) }
        var left = messages[...], done: Set<String> = []
        await withTaskGroup(of: (Message, Result<Judgment?, Error>).self) { @MainActor group in
            var running = 0
            while true {
                while running < 4, !erasing, sortIssue?.stops != true, let m = left.popFirst() {
                    running += 1
                    let ask = call && !hold(m)
                    group.addTask { do { return (m, .success(ask ? try await sorter.judge(m, people: roster) : nil)) } catch { return (m, .failure(error)) } }
                }
                guard let (m, result) = await group.next() else { break }
                running -= 1
                switch result {
                case .success(let j): if place(m, j) { done.insert(m.id) }
                case .failure(let e): if sortIssue?.stops != true { sortIssue = SortIssue(e) }
                }
            }
        }
        return Set(messages.map(\.id)).subtracting(done)
    }

    /// Updates one email in memory. Re-reading everything would stall the room on a large inbox.
    /// `fresh` means it had no desk before, so it is not in `letters` yet and was counted as waiting.
    private func refresh(_ id: String, _ now: [Person], fresh: Bool) throws {
        if people != now { try reload(); return }
        guard let a = try store.assignment(id), let m = try store.message(id) else { return }
        let l = Letter(message: m, assignment: a)
        if !fresh, let i = letters.firstIndex(where: { $0.id == id }) { letters[i] = l }
        else { letters.insert(l, at: Self.slot(for: m, in: letters)) }
        // finishSorting recounts from the database, so a running estimate is enough here.
        if fresh && waiting > 0 { waiting -= 1 }
    }

    /// Where a message goes in a newest-first list. Equal dates fall back to id, the same order the store reads them in,
    /// so the list does not depend on which sort finished first.
    static func slot(for m: Message, in ls: [Letter]) -> Int {
        func after(_ o: Message) -> Bool { o.date < m.date || (o.date == m.date && o.id < m.id) }
        var lo = 0, hi = ls.count
        while lo < hi { let mid = (lo + hi) / 2; if after(ls[mid].message) { hi = mid } else { lo = mid + 1 } }
        return lo
    }

    private func place(_ m: Message, _ judgment: Judgment?) -> Bool {
        do {
            // People and placements may have changed while waiting, so decide on fresh data.
            let now = try store.people(), existing = try store.assignment(m.id)
            if let t = judgment?.tokens { tokens += t; try store.setState("tokens", String(tokens)) }
            let a = SortingRules.decide(messageId: m.id, judgment: judgment, existing: existing, people: now, managerId: manager.id, thresholds: thresholds)
            try store.assign(a)
            if existing == nil { landed.send(a.personId) }
            try refresh(m.id, now, fresh: existing == nil)
            return true
        } catch { sortIssue = SortIssue(text: "Sorted mail could not be saved. \(error)", stops: true, retries: false, badKey: false); return false }
    }

    /// Lets the user read mail even when sorting is down.
    public func giveWaitingToManager() {
        retry?.cancel(); retry = nil
        attempt { for m in try store.waiting() { try store.assign(Assignment(messageId: m.id, personId: manager.id, source: .unsorted)); landed.send(manager.id) } }
        sortIssue = nil
    }

    public func dismissIssue() { sortIssue = nil }

    public func setThresholds(_ t: Thresholds) {
        thresholds = t
        attempt { try store.setState("fitsAny", String(t.fitsAny)); try store.setState("confidence", String(t.confidence)); try store.rebucket(t) }
    }

    // MARK: Summaries
    /// Nil when summaries are off.
    @Published public private(set) var summarizer: Summarizer?
    @Published public private(set) var lines: [String: String] = [:]
    @Published public private(set) var briefs: [String: Brief] = [:]
    /// Desks being read right now, with how many emails are done.
    @Published public private(set) var reading: [String: (done: Int, of: Int)] = [:]
    @Published public private(set) var summaryIssue: [String: SummaryError] = [:]
    @Published public private(set) var claudeTokens = (input: 0, output: 0)
    /// How many open emails a brief covers. Unread mail comes first.
    public static let briefSize = 25

    public var claudeCost: Double { Double(claudeTokens.input) / 1e6 * ClaudeSummarizer.price.input + Double(claudeTokens.output) / 1e6 * ClaudeSummarizer.price.output }
    public var summaryMode: String { (try? store.state("summaries")) ?? nil ?? "auto" }

    /// Picks the summariser from the saved choice. "auto" means on this Mac when it is available.
    public func restoreSummaries(makeClaude: ((String) -> Summarizer)? = nil, onDevice: () -> Summarizer? = OnDevice.make) {
        claudeTokens = (Int((try? store.state("claudeIn")) ?? nil ?? "") ?? 0, Int((try? store.state("claudeOut")) ?? nil ?? "") ?? 0)
        switch summaryMode {
        case "off": use(nil)
        case "claude":
            let key = ((try? secrets.read("anthropic")) ?? nil) ?? ""
            if key.isEmpty { use(nil); return }
            use((makeClaude ?? { [weak self] k in ClaudeSummarizer(key: k, usage: { i, o in Task { @MainActor in self?.addClaude(i, o) } }) })(key))
        default: use(onDevice())
        }
    }
    public func setSummaries(_ mode: String, _ s: Summarizer?) {
        attempt { try store.setState("summaries", mode) }
        use(s)
    }
    private func use(_ s: Summarizer?) {
        summarizer = s; summaryIssue = [:]
        lines = s.flatMap { try? store.summaries(model: $0.model) } ?? [:]
        briefs = ((try? store.briefs()) ?? [:]).filter { $0.value.model == s?.model }
    }
    private func addClaude(_ i: Int, _ o: Int) {
        claudeTokens = (claudeTokens.input + i, claudeTokens.output + o)
        try? store.setState("claudeIn", String(claudeTokens.input)); try? store.setState("claudeOut", String(claudeTokens.output))
    }

    /// The emails a brief is written from: open mail at the desk, unread first, then newest.
    public func briefMail(_ personId: String) -> [Letter] {
        let open = mail(for: personId).filter { !$0.message.done }
        return Array((open.filter { !$0.message.seen } + open.filter(\.message.seen)).prefix(Self.briefSize))
    }
    public static func basis(_ ls: [Letter]) -> String { ls.map(\.id).sorted().joined(separator: ",") }
    public func briefIsCurrent(_ personId: String) -> Bool { briefs[personId]?.basis == Self.basis(briefMail(personId)) }

    /// Reads the desk's mail into one-line summaries, then writes the brief. Does nothing if it is already current.
    public func summarize(_ p: Person, force: Bool = false) async {
        guard let s = summarizer, reading[p.id] == nil else { return }
        let mailHere = briefMail(p.id), basis = Self.basis(mailHere)
        if mailHere.isEmpty || (!force && briefs[p.id]?.basis == basis) { return }
        summaryIssue[p.id] = nil
        // Security mail is never sent to a summariser that would send it away. Its note stands in for a summary.
        let held = Set(s.sendsMail ? mailHere.filter { SecurityMail.matches($0.message) }.map(\.id) : [])
        for id in held where lines[id] != SecurityMail.note { lines[id] = SecurityMail.note; try? store.setSummary(id, SecurityMail.note, model: s.model) }
        let todo = mailHere.filter { lines[$0.id] == nil && !held.contains($0.id) }
        reading[p.id] = (0, todo.count)
        defer { reading[p.id] = nil }
        do {
            try await withThrowingTaskGroup(of: (String, String).self) { @MainActor group in
                var left = todo[...], running = 0
                while true {
                    while running < s.parallel, let l = left.popFirst() { running += 1; group.addTask { (l.id, try await s.line(l.message)) } }
                    guard let (id, raw) = try await group.next() else { break }
                    let text = Prompts.clean(raw); if text.isEmpty { throw SummaryError.unreadable }
                    running -= 1
                    lines[id] = text; try? store.setSummary(id, text, model: s.model)
                    if let r = reading[p.id] { reading[p.id] = (r.done + 1, r.of) }
                }
            }
            let items = mailHere.map { l in
                BriefItem(from: l.message.from.split(separator: "<").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? l.message.from,
                          subject: held.contains(l.id) ? "Security email" : l.message.subject,
                          line: held.contains(l.id) ? SecurityMail.note : lines[l.id] ?? l.message.snippet, date: l.message.date,
                          needsReply: (l.assignment.judgment?.needsReply ?? 0) >= 0.6, urgent: (l.assignment.judgment?.urgency ?? 0) >= 2.5)
            }
            let raw = try await s.brief(items, person: p)
            // Points must point at real emails here. Any without a valid source are dropped, never shown as fact.
            let points = raw.compactMap { text, refs -> Brief.Point? in
                let t = Prompts.clean(text)
                let ids = Array(NSOrderedSet(array: refs.filter { (1...mailHere.count).contains($0) }.map { mailHere[$0 - 1].id })) as! [String]
                return t.isEmpty || ids.isEmpty ? nil : Brief.Point(text: t, sources: ids)
            }.prefix(5)
            guard !points.isEmpty else { throw SummaryError.unreadable }
            let b = Brief(points: Array(points), basis: basis, model: s.model)
            briefs[p.id] = b; try? store.setBrief(p.id, b)
        } catch is CancellationError {
        } catch { summaryIssue[p.id] = error as? SummaryError ?? .unreadable }
    }

    // MARK: Jev
    public var usesJev: Bool { (sorter as? JevSorter)?.client.hasKey == true }
    public var costEstimate: Double { Double(tokens) / 1_000_000 * JevClient.dollarsPerMillionTokens }

    /// Checks the key first, then saves it. Nothing is stored unless TypeSafe accepts it.
    public func connectJev(_ key: String) async -> String? {
        let client = makeClient(key)
        do { try await client.verify() } catch { return (error as? JevError)?.message ?? "The key could not be checked." }
        do { try secrets.write("typesafe", key.trimmingCharacters(in: .whitespacesAndNewlines)); try store.setState("jev", "on") }
        catch { return "The key could not be saved in Keychain. \(error)" }
        sorter = JevSorter(client); sortIssue = nil
        return nil
    }
    /// Keychain is only opened when Jev was connected before, so a new user never sees a prompt.
    public func restoreJev() {
        guard (try? store.state("jev")) == "on" else { return }
        // Without its key Jev refuses every email. Falling back to keywords would misfile real mail silently.
        var key = ""
        do { key = try secrets.read("typesafe") ?? "" } catch { problem = "Your Jev key could not be read from Keychain. \(error)" }
        sorter = JevSorter(makeClient(key))
        if key.isEmpty { sortIssue = SortIssue(JevError.noKey) }
    }
    public func disconnectJev() {
        retry?.cancel(); retry = nil
        do { try secrets.remove("typesafe"); try store.setState("jev", "off"); sorter = isDemo ? DemoSorter() : JevSorter(makeClient("")); sortIssue = nil }
        catch { problem = "The key could not be removed. \(error)" }
    }

    public struct Trial: Identifiable, Equatable, Sendable { public let message: Message; public let person: Person?; public var id: String { message.id } }
    /// Shows where recent mail would go with this draft in the office. Saves nothing.
    public func trial(_ draft: Person, limit: Int = 8) async -> Result<[Trial], JevError> {
        let office = people.filter { $0.id != draft.id } + [draft]
        let sorter = self.sorter
        let recent = letters.filter { !$0.message.done && !(sorter.sendsMail && SecurityMail.matches($0.message)) }.prefix(limit).map(\.message)
        var out: [Trial] = []
        do {
            for m in recent {
                try Task.checkCancellation()
                let j = try await sorter.judge(m, people: office)
                if let t = j.tokens { tokens += t; try store.setState("tokens", String(tokens)) }
                let a = SortingRules.decide(messageId: m.id, judgment: j, existing: nil, people: office, managerId: manager.id, thresholds: thresholds)
                out.append(Trial(message: m, person: a.source == .jev ? office.first { $0.id == a.personId } : nil))
            }
            return .success(out)
        } catch { return .failure(error as? JevError ?? .unreadable) }
    }

    // MARK: Demo
    public func seedDemo() async {
        guard isDemo, (try? store.state("demoNext")) == nil else { return }
        attempt { for p in DemoMail.people { try store.save(p) }; try store.setState("demoNext", "12") }
        let now = Date()
        await receive((0..<12).map { DemoMail.message($0, date: now.addingTimeInterval(Double($0 - 13) * 2400)) })
        attempt { for id in ["demo-1", "demo-13", "demo-3"] { try store.setSeen(id) } }
    }
    public func deliverDemo() async {
        guard isDemo else { return }
        let n = Int((try? store.state("demoNext")) ?? "") ?? 0
        attempt { try store.setState("demoNext", String(n + 1)) }
        await receive([DemoMail.message(n)])
    }
    public func resetDemo() async {
        guard isDemo else { return }
        selected = nil; notice = nil
        let keep = ["jev", "tokens", "fitsAny", "confidence", "summaries", "claudeIn", "claudeOut"].compactMap { k in ((try? store.state(k)) ?? nil).map { (k, $0) } }
        attempt { try store.eraseAll(); for (k, v) in keep { try store.setState(k, v) } }
        do { _ = try store.manager(); try reload() } catch { problem = "\(error)" }
        use(summarizer)
        await seedDemo()
    }
}
