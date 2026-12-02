import Foundation

public protocol Sorter: Sendable {
    /// Shown in the interface, so nobody mistakes demo matching for Jev.
    var label: String { get }
    /// False only when mail never leaves the Mac. Security mail is held back from any sorter that sends it.
    var sendsMail: Bool { get }
    func judge(_ message: Message, people: [Person]) async throws -> Judgment
}

public extension Sorter { var sendsMail: Bool { true } }

/// Keyword matching for demo mode only. It is not a preview of Jev's accuracy.
public struct DemoSorter: Sorter {
    public let label = "Demo keyword match"
    public let sendsMail = false
    public init() {}

    private static let stop: Set<String> = ["anything", "about", "from", "that", "this", "with", "need", "needs", "mail", "email", "emails", "something", "updates", "product", "confirmations"]
    static func words(_ s: String) -> Set<String> {
        Set(s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(String.init).filter { $0.count > 3 && !stop.contains($0) })
    }

    public func judge(_ message: Message, people: [Person]) async throws -> Judgment {
        let text = Self.words([message.from, message.subject, message.excerpt, message.snippet].joined(separator: " "))
        var score: [String: Double] = [:]
        for p in people where !p.isManager {
            let preset = Preset.all.first { $0.id == p.category }
            let mine = preset.map { Set($0.keywords) } ?? Self.words(p.category + " " + p.details)
            var s = Double(mine.intersection(text).count) + Double(Self.words(p.include).intersection(text).count) * 2
            if !Self.words(p.exclude).isDisjoint(with: text) { s = 0 }
            score[p.id] = s
        }
        let total = score.values.reduce(0, +)
        let best = score.max { ($0.value, $1.key) < ($1.value, $0.key) }
        let conf = total > 0 ? (best?.value ?? 0) / total : 0
        return Judgment(probabilities: score.mapValues { total > 0 ? $0 / total : 0 }, choice: best?.key ?? "", confidence: conf,
                        fitsAny: total > 0 ? 0.95 : 0.1, needsReply: text.contains("reply") ? 0.9 : 0.1,
                        urgency: text.contains("urgent") || text.contains("overdue") ? 3 : 1, model: "demo")
    }
}
