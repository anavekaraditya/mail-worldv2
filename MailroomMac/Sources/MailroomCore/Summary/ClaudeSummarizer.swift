import Foundation

/// Summaries from Claude through Anthropic's Messages API. Never logs the key, mail or responses.
public struct ClaudeSummarizer: Summarizer {
    public static let modelID = "claude-opus-5-5"
    /// Published price per million tokens, for the estimate in Settings.
    public static let price = (input: 4.0, output: 20.0)
    public let label = "Claude"
    public var model: String { Self.modelID }
    public let parallel = 4
    private static let url = URL(string: "https://api.anthropic.com/v1/messages")!
    private let key: String, session: URLSession
    private let sleep: @Sendable (Double) async throws -> Void
    private let usage: @Sendable (Int, Int) -> Void

    public init(key: String, session: URLSession = JevClient.privateSession(),
                sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) },
                usage: @escaping @Sendable (Int, Int) -> Void = { _, _ in }) {
        self.key = key.trimmingCharacters(in: .whitespacesAndNewlines); self.session = session; self.sleep = sleep; self.usage = usage
    }

    /// Checks the key without sending any mail.
    public func verify() async throws {
        var r = URLRequest(url: URL(string: "https://api.anthropic.com/v1/models")!)
        headers(&r)
        _ = try await send(r)
    }

    public func line(_ m: Message) async throws -> String {
        let schema: [String: Any] = ["type": "object", "properties": ["summary": ["type": "string"]], "required": ["summary"], "additionalProperties": false]
        let o = try await ask(Prompts.line, Prompts.email(m, limit: 6000), schema: schema)
        guard let s = o["summary"] as? String, !s.trimmingCharacters(in: .whitespaces).isEmpty else { throw SummaryError.unreadable }
        return Prompts.clean(s)
    }

    public func brief(_ items: [BriefItem], person: Person) async throws -> [(text: String, refs: [Int])] {
        let point: [String: Any] = ["type": "object", "properties": ["text": ["type": "string"], "emails": ["type": "array", "items": ["type": "integer"]]],
                                    "required": ["text", "emails"], "additionalProperties": false]
        let schema: [String: Any] = ["type": "object", "properties": ["points": ["type": "array", "items": point]], "required": ["points"], "additionalProperties": false]
        let o = try await ask(Prompts.brief(person), Prompts.items(items), schema: schema)
        guard let pts = o["points"] as? [[String: Any]] else { throw SummaryError.unreadable }
        return pts.compactMap { p in
            guard let t = p["text"] as? String else { return nil }
            return (Prompts.clean(t), (p["emails"] as? [NSNumber] ?? []).map(\.intValue))
        }
    }

    private func headers(_ r: inout URLRequest) {
        r.setValue(key, forHTTPHeaderField: "x-api-key")
        r.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
    }

    private func ask(_ system: String, _ text: String, schema: [String: Any]) async throws -> [String: Any] {
        guard !key.isEmpty else { throw SummaryError.badKey }
        var r = URLRequest(url: Self.url); r.httpMethod = "POST"
        headers(&r)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // If a safety check declines, the API retries on a fallback model it chooses by category.
        r.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        let body: [String: Any] = [
            "model": Self.modelID, "max_tokens": 4000, "system": system, "fallbacks": "default",
            "output_config": ["effort": "low", "format": ["type": "json_schema", "schema": schema]],
            "messages": [["role": "user", "content": text]]
        ]
        r.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        let data = try await send(r)
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw SummaryError.unreadable }
        if let u = o["usage"] as? [String: Any] { usage((u["input_tokens"] as? NSNumber)?.intValue ?? 0, (u["output_tokens"] as? NSNumber)?.intValue ?? 0) }
        if o["stop_reason"] as? String == "refusal" { throw SummaryError.declined }
        guard o["stop_reason"] as? String != "max_tokens",
              let text = (o["content"] as? [[String: Any]])?.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let out = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw SummaryError.unreadable }
        return out
    }

    private func send(_ r: URLRequest) async throws -> Data {
        for attempt in 0..<4 {
            let last = attempt == 3
            let data: Data, resp: URLResponse
            do { (data, resp) = try await session.data(for: r) }
            catch { if Task.isCancelled { throw CancellationError() }; if last { throw SummaryError.offline }; try await sleep(pow(2, Double(attempt))); continue }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200: return data
            case 401, 403: throw SummaryError.badKey
            case 429, 500...599:
                if last { throw SummaryError.busy }
                try await sleep(JevClient.retryDelay((resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "retry-after"), attempt: attempt))
            case 413: throw SummaryError.tooLong
            default: throw SummaryError.rejected(status)
            }
        }
        throw SummaryError.busy
    }
}
