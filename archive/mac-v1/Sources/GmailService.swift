import Foundation

protocol GmailService {
    func connect() async throws
    func fetchMessages() async throws -> [MailMessage]
    func disconnect()
}

struct FixtureGmailService: GmailService {
    func connect() async throws { }
    func fetchMessages() async throws -> [MailMessage] { FixtureMessages.all }
    func disconnect() { }
}

// OAuth implementation seam. Keep token exchange and scopes behind this type
// when Google credentials are introduced; the scene/store remains unchanged.
struct OAuthGmailService: GmailService {
    let clientID: String
    func connect() async throws { }
    func fetchMessages() async throws -> [MailMessage] { [] }
    func disconnect() { }
}
