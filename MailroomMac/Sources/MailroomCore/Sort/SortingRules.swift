import Foundation

public struct Thresholds: Equatable, Sendable {
    public var fitsAny: Double
    public var confidence: Double
    public init(fitsAny: Double = 0.5, confidence: Double = 0.75) { self.fitsAny = fitsAny; self.confidence = confidence }
}

/// Pure decision rules: the same judgment and thresholds always give the same desk.
public enum SortingRules {
    public static func decide(messageId: String, judgment: Judgment?, existing: Assignment?,
                              people: [Person], managerId: String, thresholds: Thresholds = Thresholds()) -> Assignment {
        if let existing, existing.source == .user { return existing }
        let workers = Set(people.filter { !$0.isManager }.map(\.id))
        guard let judgment, workers.contains(judgment.choice),
              judgment.fitsAny >= thresholds.fitsAny, judgment.confidence >= thresholds.confidence else {
            return Assignment(messageId: messageId, personId: managerId, source: .unsorted, judgment: judgment)
        }
        return Assignment(messageId: messageId, personId: judgment.choice, source: .jev, judgment: judgment)
    }
}
