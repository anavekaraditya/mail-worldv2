import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Summaries from Apple's on-device model. Mail never leaves the Mac.
public enum OnDevice {
    /// Nil when it can be used; otherwise why not, in words for the user.
    public static var problem: String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.appleIntelligenceNotEnabled): return "Turn on Apple Intelligence in System Settings to summarise on this Mac."
            case .unavailable(.deviceNotEligible): return "This Mac cannot run Apple's on-device model."
            case .unavailable(.modelNotReady): return "Apple's on-device model is still downloading. Try again later."
            case .unavailable: return "Apple's on-device model is not available right now."
            }
        }
        #endif
        return "Summarising on this Mac needs macOS 26 or later."
    }
    public static func make() -> Summarizer? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), problem == nil { return AppleSummarizer() }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable struct LineOut {
    @Guide(description: "One plain sentence of at most 25 words")
    var summary: String
}
@available(macOS 26.0, *)
@Generable struct PointOut {
    @Guide(description: "One short plain sentence")
    var text: String
    @Guide(description: "The numbers of the emails this point is based on")
    var emails: [Int]
}
@available(macOS 26.0, *)
@Generable struct BriefOut {
    @Guide(description: "1 to 4 points, most important first", .count(1...4))
    var points: [PointOut]
}

@available(macOS 26.0, *)
struct AppleSummarizer: Summarizer {
    let label = "On this Mac"
    let model = "apple-on-device"
    /// The on-device model works through one request at a time.
    let parallel = 1
    let sendsMail = false

    private func run<T: Generable>(_ instructions: String, _ text: String, _ type: T.Type) async throws -> T {
        do { return try await LanguageModelSession(instructions: instructions).respond(to: text, generating: type).content }
        catch let e as LanguageModelSession.GenerationError {
            switch e {
            case .exceededContextWindowSize: throw SummaryError.tooLong
            case .guardrailViolation, .refusal: throw SummaryError.declined
            case .assetsUnavailable: throw SummaryError.unavailable(OnDevice.problem ?? "Apple's on-device model is not available right now.")
            case .rateLimited, .concurrentRequests: throw SummaryError.busy
            default: throw SummaryError.unreadable
            }
        }
    }
    func line(_ m: Message) async throws -> String {
        // The on-device model reads about 4,000 tokens, so the email is trimmed to fit with room to answer.
        Prompts.clean(try await run(Prompts.line, Prompts.email(m, limit: 2500), LineOut.self).summary)
    }
    func brief(_ items: [BriefItem], person: Person) async throws -> [(text: String, refs: [Int])] {
        try await run(Prompts.brief(person), Prompts.items(items), BriefOut.self).points.map { (Prompts.clean($0.text), $0.emails) }
    }
}
#endif
