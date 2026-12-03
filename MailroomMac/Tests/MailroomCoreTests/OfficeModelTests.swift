import XCTest
@testable import MailroomCore

private struct Flaky: Sorter { let label = "x"; func judge(_ m: Message, people: [Person]) async throws -> Judgment { throw StoreError(description: "down") } }
/// Runs a hook mid-request, to act like a user changing things while the network is slow.
private final class Hooked: Sorter, @unchecked Sendable {
    let label = "x"; var hook: (@MainActor () -> Void)?
    func judge(_ m: Message, people: [Person]) async throws -> Judgment {
        await hook?()
        return Judgment(probabilities: [:], choice: people.last!.id, confidence: 1, fitsAny: 1, needsReply: 0, urgency: 0, model: "t")
    }
}

/// Remembers every email it was asked about, like a sorter that sends mail away.
private final class Counting: Sorter, @unchecked Sendable {
    let label = "x"; let lock = NSLock(); var asked: [String] = []
    func judge(_ m: Message, people: [Person]) async throws -> Judgment {
        lock.withLock { asked.append(m.id) }
        return Judgment(probabilities: [:], choice: people.last!.id, confidence: 1, fitsAny: 1, needsReply: 0, urgency: 0, model: "t")
    }
}

@MainActor
final class OfficeModelTests: XCTestCase {
    private func demo() async throws -> OfficeModel { let o = try OfficeModel(store: Store()); await o.seedDemo(); return o }

    func testSeedSortsAndLeavesAmbiguousMailWithManager() async throws {
        let o = try await demo()
        XCTAssertEqual(o.workers.count, 4); XCTAssertEqual(o.letters.count, 12); XCTAssertEqual(o.waiting, 0)
        XCTAssertTrue(o.unsorted.contains { $0.message.subject == "Quick thought" })
        XCTAssertTrue(o.mail(for: o.workers[0].id).contains { $0.message.subject.contains("statement") })
        await o.seedDemo(); XCTAssertEqual(o.letters.count, 12)
    }
    func testBulkDoneAndMoveUndoAsOneStep() async throws {
        let o = try await demo(), mine = o.mail(for: o.manager.id), fin = o.workers[0]
        o.setDone(mine, true); XCTAssertTrue(o.mail(for: o.manager.id).allSatisfy(\.message.done))
        o.undo(); XCTAssertEqual(o.mail(for: o.manager.id).map(\.message.done), mine.map(\.message.done))
        o.move(mine, to: fin); XCTAssertTrue(o.mail(for: o.manager.id).isEmpty)
        XCTAssertTrue(o.mail(for: fin.id).filter { l in mine.contains { $0.id == l.id } }.allSatisfy { $0.assignment.source == .user })
        await o.resortUnsorted(all: true); XCTAssertTrue(o.mail(for: o.manager.id).isEmpty, "moving many is a user choice too")
        o.undo(); XCTAssertEqual(Set(o.mail(for: o.manager.id).map(\.id)), Set(mine.map(\.id)))
        let again = try OfficeModel(store: o.store); XCTAssertEqual(again.letters, o.letters)
    }
    func testValidation() async throws {
        let o = try await demo()
        XCTAssertEqual(o.validate(Person(name: "  ", category: "x", details: "d")), .name)
        XCTAssertEqual(o.validate(Person(name: "A", category: "", details: "d")), .category)
        XCTAssertEqual(o.validate(Person(name: "A", category: "x", details: " ")), .details)
        XCTAssertEqual(o.validate(Person(name: "A", category: " payments ", details: "d")), .taken)
        XCTAssertNil(o.validate(o.workers[0])); XCTAssertNil(o.validate(o.manager))
    }
    func testNewPersonPicksUpUnsortedMailOnResort() async throws {
        let o = try await demo()
        let otto = Person(name: "Otto", category: "Travel", details: Preset.all[6].details)
        XCTAssertTrue(o.save(otto)); XCTAssertEqual(o.notice?.action, .resort); XCTAssertEqual(o.selected, otto.id)
        await o.resortUnsorted()
        XCTAssertEqual(o.mail(for: otto.id).map(\.message.subject), ["Your boarding pass"])
    }
    func testCustomCategoryAndNeverInclude() async throws {
        let o = try await demo()
        XCTAssertTrue(o.save(Person(name: "Gus", category: "Dinner plans", details: "dinner weekend")))
        await o.resortUnsorted()
        XCTAssertEqual(o.mail(for: o.selected!).map(\.message.subject), ["Sunday dinner?"])
        var fin = o.workers.first { $0.name == "Fin" }!; fin.exclude = "Meridian"; XCTAssertTrue(o.save(fin))
        await o.receive([{ var m = DemoMail.message(7); m.id = "again"; return m }()])
        XCTAssertFalse(o.mail(for: fin.id).contains { $0.id == "again" })
    }
    func testMoveUndoAndSticking() async throws {
        let o = try await demo(); let l = o.unsorted[0], fin = o.workers[0]
        o.move(l, to: fin); XCTAssertTrue(o.mail(for: fin.id).contains { $0.id == l.id })
        o.undo(); XCTAssertEqual(o.letters.first { $0.id == l.id }, l)
        o.move(l, to: fin); await o.resortUnsorted(); XCTAssertTrue(o.mail(for: fin.id).contains { $0.id == l.id })
        // Keeping something with the manager on purpose takes it off the unsorted pile.
        let k = o.unsorted[0]; o.move(k, to: o.manager); XCTAssertFalse(o.unsorted.contains { $0.id == k.id })
    }
    func testDoneUndoAndDeskCounts() async throws {
        let o = try await demo(); let p = o.workers[0], l = o.mail(for: p.id)[0]
        func desk() -> DeskState { o.desks.first { $0.person.id == p.id }! }
        let open = desk().open
        o.setDone(l, true); XCTAssertEqual(desk().open, open - 1)
        o.undo(); XCTAssertEqual(desk().open, open)
        XCTAssertTrue(desk().urgent)
        o.markSeen(o.mail(for: p.id).map(\.id)); XCTAssertEqual(desk().unseen, 0); XCTAssertFalse(desk().urgent)
    }
    func testRemoveMovesMailAndClosesDrawer() async throws {
        let o = try await demo(); let p = o.workers[0], n = o.mail(for: p.id).count, u = o.unsorted.count
        o.selected = p.id; o.remove(p)
        XCTAssertNil(o.selected); XCTAssertEqual(o.unsorted.count, u + n); XCTAssertEqual(o.letters.count, 12)
    }
    func testFailedSortKeepsMailWaiting() async throws {
        let s = try Store(), o = try OfficeModel(store: s, sorter: Flaky())
        XCTAssertTrue(o.save(Person(name: "A", category: "a", details: "a")))
        await o.receive([DemoMail.message(0)])
        XCTAssertEqual(o.waiting, 1); XCTAssertNotNil(o.sortIssue); XCTAssertFalse(o.sorting)
        let again = try OfficeModel(store: s); await again.sortWaiting(); XCTAssertEqual(again.waiting, 0)
    }
    func testPersonRemovedMidRequestFallsBackToManager() async throws {
        let h = Hooked(), o = try OfficeModel(store: Store(), sorter: h)
        let a = Person(name: "A", category: "a", details: "a"); o.save(a)
        h.hook = { o.remove(a) }
        await o.receive([DemoMail.message(0)])
        XCTAssertEqual(o.letters.first?.assignment.personId, o.manager.id); XCTAssertNil(o.problem)
    }
    func testMailArrivingDuringSortIsNotLeftBehind() async throws {
        let h = Hooked(), o = try OfficeModel(store: Store(), sorter: h)
        o.save(Person(name: "A", category: "a", details: "a"))
        h.hook = { _ = try? o.store.insert([DemoMail.message(1)]) }
        await o.receive([DemoMail.message(0)])
        XCTAssertEqual(o.waiting, 0); XCTAssertEqual(o.letters.count, 2)
    }
    func testNoPeopleMeansManagerWithoutCallingSorter() async throws {
        let o = try OfficeModel(store: Store(), sorter: Flaky())
        await o.receive([DemoMail.message(0)])
        XCTAssertEqual(o.unsorted.count, 1); XCTAssertNil(o.problem)
    }
    func testSecurityMailIsNeverSentToTheSorter() async throws {
        let c = Counting(), o = try OfficeModel(store: Store(), sorter: c); await o.seedDemo()
        let code = Message(id: "code", threadId: "t", from: "Bank <no-reply@bank.example>", subject: "Your verification code", snippet: "Use 482913 to sign in.")
        await o.receive([code, Message(id: "lunch", threadId: "u", from: "Ann", subject: "Lunch on Friday?", snippet: "Are you free?")])
        XCTAssertFalse(c.asked.contains("code")); XCTAssertTrue(c.asked.contains("lunch"))
        XCTAssertTrue(o.unsorted.contains { $0.id == "code" }, "it waits with the manager")
        _ = await o.trial(o.workers[0], limit: 50); XCTAssertEqual(c.asked.filter { $0 == "code" }.count, 0)
        await o.resortUnsorted(all: true); XCTAssertFalse(c.asked.contains("code"))
    }
    func testResetDemo() async throws {
        let o = try await demo(); o.remove(o.workers[0]); await o.resetDemo()
        XCTAssertEqual(o.workers.count, 4); XCTAssertEqual(o.letters.count, 12)
    }
}
