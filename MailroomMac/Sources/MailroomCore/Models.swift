import Foundation

/// How a person is drawn. Stored as JSON so new parts never need a migration.
public struct Look: Codable, Equatable, Sendable {
    public enum Hair: String, Codable, CaseIterable, Sendable { case crop, bob, curls, bun, swoop, long }
    public enum Outfit: String, Codable, CaseIterable, Sendable { case hoodie, shirt, cardigan, overalls }
    public enum Accessory: String, Codable, CaseIterable, Sendable { case none, glasses, headphones, cap }

    public var skin: UInt32
    public var hair: Hair
    public var hairColor: UInt32
    public var outfit: Outfit
    public var accent: UInt32
    public var accessory: Accessory

    public init(skin: UInt32 = 0xE8B48F, hair: Hair = .crop, hairColor: UInt32 = 0x2A1A1E,
                outfit: Outfit = .hoodie, accent: UInt32 = 0xEFE9E4, accessory: Accessory = .none) {
        self.skin = skin; self.hair = hair; self.hairColor = hairColor
        self.outfit = outfit; self.accent = accent; self.accessory = accessory
    }
}

public struct Person: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var category: String
    public var details: String
    public var include: String
    public var exclude: String
    public var look: Look
    /// Stable desk position. Zero belongs to the manager.
    public var slot: Int
    public var isManager: Bool

    public init(id: String = UUID().uuidString, name: String, category: String, details: String = "",
                include: String = "", exclude: String = "", look: Look = Look(), slot: Int = 0, isManager: Bool = false) {
        self.id = id; self.name = name; self.category = category; self.details = details
        self.include = include; self.exclude = exclude; self.look = look; self.slot = slot; self.isManager = isManager
    }
}

public struct Message: Identifiable, Equatable, Sendable {
    public var id: String
    public var threadId: String
    public var from: String
    public var to: String
    public var subject: String
    public var snippet: String
    public var excerpt: String
    public var date: Date
    public var hasUnsubscribe: Bool
    public var seen: Bool
    public var done: Bool

    public init(id: String, threadId: String, from: String, to: String = "", subject: String, snippet: String,
                excerpt: String = "", date: Date = Date(), hasUnsubscribe: Bool = false, seen: Bool = false, done: Bool = false) {
        self.id = id; self.threadId = threadId; self.from = from; self.to = to; self.subject = subject
        self.snippet = snippet; self.excerpt = excerpt; self.date = date
        self.hasUnsubscribe = hasUnsubscribe; self.seen = seen; self.done = done
    }
}

/// What the sorter said about one message.
public struct Judgment: Codable, Equatable, Sendable {
    public var probabilities: [String: Double]   // person id -> probability
    public var choice: String
    public var confidence: Double
    public var fitsAny: Double
    public var needsReply: Double
    public var urgency: Double                   // 0...3
    public var model: String
    public var tokens: Int?

    public init(probabilities: [String: Double], choice: String, confidence: Double, fitsAny: Double,
                needsReply: Double, urgency: Double, model: String, tokens: Int? = nil) {
        self.probabilities = probabilities; self.choice = choice; self.confidence = confidence
        self.fitsAny = fitsAny; self.needsReply = needsReply; self.urgency = urgency; self.model = model; self.tokens = tokens
    }
}

public struct Assignment: Equatable, Sendable {
    public enum Source: String, Sendable { case jev, user, unsorted }
    public var messageId: String
    public var personId: String
    public var source: Source
    public var judgment: Judgment?

    public init(messageId: String, personId: String, source: Source, judgment: Judgment? = nil) {
        self.messageId = messageId; self.personId = personId; self.source = source; self.judgment = judgment
    }
}
