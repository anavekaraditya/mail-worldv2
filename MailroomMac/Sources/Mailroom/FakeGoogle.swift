import Foundation
import MailroomCore

/// Stands in for Google in renders and self tests. Never reaches the network.
final class FakeGoogle: URLProtocol {
    nonisolated(unsafe) static var expired = false
    nonisolated(unsafe) static var extra: [String] = []
    nonisolated(unsafe) static var signed = 0
    static var old = (0..<14).map { "a\($0)" }
    static let start = Date()
    static var session: URLSession { JevClient.privateSession([FakeGoogle.self]) }
    static let client = GoogleClient(id: "simulated.apps.googleusercontent.com", secret: nil)
    /// Plays the browser: approves and returns to the app.
    static func approve(_ url: URL) {
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func v(_ n: String) -> String { q.first { $0.name == n }?.value ?? "" }
        let back = URL(string: "\(v("redirect_uri"))/?code=C&state=\(v("state"))")!
        Task.detached { _ = try? await URLSession.shared.data(from: back) }
    }
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        let id = request.url!.lastPathComponent
        var code = 200, out: [String: Any] = [:]
        switch id {
        case "token": if Self.expired { code = 400 } else { out = ["access_token": "A", "refresh_token": "R", "expires_in": 3600, "scope": "https://www.googleapis.com/auth/gmail.readonly"] }
        case "revoke": break
        case _ where Self.expired: code = 401
        case "profile": out = ["emailAddress": "you@example.com", "historyId": "1"]
        case "history": out = ["historyId": "2", "history": Self.extra.map { ["messagesAdded": [["message": ["id": $0]]]] }]
        case "messages": out = ["messages": Self.old.map { ["id": $0] }]
        default:
            let m = DemoMail.message(Int(id.dropFirst()) ?? 0), fresh = Self.extra.contains(id)
            // Fixed spacing from one start time, so the order never depends on which fetch finished first.
            let n = Double(Int(id.dropFirst()) ?? 0)
            let ms = (Self.start.timeIntervalSince1970 + (fresh ? 60 : -86400 - n * 600)) * 1000
            out = ["id": id, "threadId": "abc", "labelIds": ["INBOX", "UNREAD"], "snippet": m.snippet, "internalDate": String(Int(ms)),
                   "payload": ["mimeType": "text/html", "headers": [["name": "From", "value": m.from], ["name": "Subject", "value": m.subject]], "body": ["data": Data("<p>\(m.excerpt)</p>".utf8).base64EncodedString()]] as [String: Any]]
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: out)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}
