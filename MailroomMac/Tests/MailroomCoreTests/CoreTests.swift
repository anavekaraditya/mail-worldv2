import XCTest
@testable import MailroomCore

final class CoreTests: XCTestCase {
    private func judgment(_ id: String, confidence: Double = 0.9, fits: Double = 0.9) -> Judgment {
        Judgment(probabilities: [id: confidence], choice: id, confidence: confidence, fitsAny: fits, needsReply: 0, urgency: 1, model: "test")
    }
    private func mail(_ id: String) -> Message { Message(id: id, threadId: id, from: "a@b.c", subject: "s", snippet: "x") }
    private func office() throws -> (Store, Person, Person) {
        let s = try Store(); let m = try s.manager()
        return (s, m, try s.save(Person(name: "Fin", category: "Payments")))
    }

    func testDecisionOrder() throws {
        let (_, boss, fin) = try office()
        func decide(_ j: Judgment?, _ e: Assignment? = nil, _ p: [Person]? = nil) -> Assignment {
            SortingRules.decide(messageId: "1", judgment: j, existing: e, people: p ?? [boss, fin], managerId: boss.id)
        }
        XCTAssertEqual(decide(judgment(fin.id)).personId, fin.id)
        XCTAssertEqual(decide(judgment(fin.id, confidence: 0.75, fits: 0.5)).personId, fin.id)
        XCTAssertEqual(decide(judgment(fin.id, confidence: 0.74)).personId, boss.id)
        XCTAssertEqual(decide(judgment(fin.id, fits: 0.49)).source, .unsorted)
        XCTAssertEqual(decide(judgment("stranger")).personId, boss.id)
        XCTAssertEqual(decide(nil, nil, [boss]).personId, boss.id)
        let mine = Assignment(messageId: "1", personId: boss.id, source: .user)
        XCTAssertEqual(decide(judgment(fin.id), mine), mine)
    }

    func testUserMoveSurvivesLateSortAndRebucket() throws {
        let (s, boss, fin) = try office()
        try s.insert([mail("1")]); try s.move("1", to: boss.id)
        try s.assign(Assignment(messageId: "1", personId: fin.id, source: .jev, judgment: judgment(fin.id)))
        try s.rebucket(Thresholds())
        XCTAssertEqual(try s.assignments()["1"]?.personId, boss.id)
    }

    func testRebucketUsesSavedJudgments() throws {
        let (s, boss, fin) = try office()
        try s.insert([mail("1")])
        try s.assign(Assignment(messageId: "1", personId: fin.id, source: .jev, judgment: judgment(fin.id, confidence: 0.8)))
        try s.rebucket(Thresholds(confidence: 0.85)); XCTAssertEqual(try s.assignments()["1"]?.personId, boss.id)
        try s.rebucket(Thresholds(confidence: 0.7)); XCTAssertEqual(try s.assignments()["1"]?.personId, fin.id)
    }

    func testRemovalKeepsMailAndFreesDesk() throws {
        let (s, boss, fin) = try office()
        try s.insert([mail("1")]); try s.move("1", to: fin.id)
        try s.removePerson(fin.id)
        XCTAssertEqual(try s.assignments()["1"]?.personId, boss.id)
        XCTAssertEqual(try s.assignments()["1"]?.source, .unsorted)
        XCTAssertThrowsError(try s.removePerson(boss.id))
        XCTAssertEqual(try s.save(Person(name: "New", category: "X")).slot, fin.slot)
    }

    func testDuplicateMailIsIgnoredAndWaitingIsTracked() throws {
        let (s, _, fin) = try office()
        XCTAssertEqual(try s.insert([mail("1"), mail("1")]).count, 1)
        XCTAssertEqual(try s.waiting().map(\.id), ["1"])
        try s.move("1", to: fin.id)
        XCTAssertTrue(try s.waiting().isEmpty)
    }

    func testPersistsAcrossReopenAndHostileTextIsInert() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".sqlite"
        let name = "x'); DROP TABLE person;--"
        do { let s = try Store(path: path); _ = try s.manager()
             try s.save(Person(name: name, category: "c", look: Look(hair: .curls)))
             try s.insert([mail("1")], cursor: "42") }
        let again = try Store(path: path)
        XCTAssertEqual(try again.people().last?.name, name)
        XCTAssertEqual(try again.people().last?.look.hair, .curls)
        XCTAssertEqual(try again.state("historyId"), "42")
    }

    func testLayoutEverySeatReachable() {
        for n in [0, 1, 6, 24, 60] {
            let l = OfficeLayout(highestSlot: n)
            XCTAssertGreaterThan(l.slots.count, n)
            for s in l.slots.indices { XCTAssertNotNil(l.path(from: l.door, to: l.seat(s)), "slot \(s) with \(n) people") }
        }
        XCTAssertEqual(Array(OfficeLayout(highestSlot: 60).slots.prefix(20)), OfficeLayout(highestSlot: 0).slots)
    }
}
