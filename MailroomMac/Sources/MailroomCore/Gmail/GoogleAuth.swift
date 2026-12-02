import Foundation
import CryptoKit
import Network
import Security

public enum GmailError: Error, Equatable, Sendable {
    case badFile, declined, timedOut, missingScope, signedOut, offline, busy, apiOff, unreadable, historyExpired, gone, otherAccount(String), rejected(Int)
    public var message: String {
        switch self {
        case .badFile: return "That is not a Google client file for a Desktop app."
        case .declined: return "Google sign-in was cancelled."
        case .timedOut: return "Google sign-in took too long. Try again."
        case .missingScope: return "Mailroom needs permission to view your email. Sign in again and tick that box."
        case .signedOut: return "Your Google sign-in expired."
        case .offline: return "Google could not be reached."
        case .busy: return "Gmail asked Mailroom to slow down."
        case .apiOff: return "The Gmail API is turned off in your Google Cloud project."
        case .unreadable: return "Google sent an answer Mailroom could not read."
        case .historyExpired: return "Gmail needs a fresh check."
        case .gone: return "That email no longer exists in Gmail."
        case .otherAccount(let a): return "This office belongs to \(a). Disconnect it and erase its mail before using another account."
        case .rejected(let c): return "Google refused the request (error \(c))."
        }
    }
}

/// The file Google gives a Desktop app client. Addresses inside it are ignored: a tampered file must not redirect sign-in.
public struct GoogleClient: Codable, Equatable, Sendable {
    public let id: String, secret: String?
    public init(id: String, secret: String?) { self.id = id; self.secret = secret }
    public init(file: Data) throws {
        guard file.count < 100_000, let o = try? JSONSerialization.jsonObject(with: file) as? [String: Any], let d = o["installed"] as? [String: Any],
              let id = d["client_id"] as? String, id.hasSuffix(".apps.googleusercontent.com") else { throw GmailError.badFile }
        self.id = id; secret = d["client_secret"] as? String
    }
}

/// Everything needed to sign in again. Kept only in Keychain.
struct GoogleGrant: Codable, Equatable, Sendable { var client: GoogleClient; var refresh: String }

public struct SignInRequest: Sendable {
    public let url: URL
    let verifier: String, state: String, redirect: String

    static let scope = "https://www.googleapis.com/auth/gmail.readonly"
    static func random() -> String {
        var b = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, b.count, &b) == errSecSuccess)
        return base64url(Data(b))
    }
    static func base64url(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    init(client: GoogleClient, port: UInt16) {
        verifier = Self.random(); state = Self.random(); redirect = "http://127.0.0.1:\(port)"
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [("client_id", client.id), ("redirect_uri", redirect), ("response_type", "code"), ("scope", Self.scope),
                        ("code_challenge", Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8))))), ("code_challenge_method", "S256"),
                        ("state", state), ("access_type", "offline"), ("prompt", "consent")].map { URLQueryItem(name: $0.0, value: $0.1) }
        url = c.url!
    }
}

/// Waits for Google's answer on this Mac only. Ignores anything without the exact state it issued.
final class Loopback: @unchecked Sendable {
    private let queue = DispatchQueue(label: "mailroom.signin")
    private let listener: NWListener
    private var state: String?, answer: Result<String, GmailError>?
    private var waiter: CheckedContinuation<String, Error>?
    private var open: [NWConnection] = []

    init() throws {
        let p = NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: p)
    }
    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [weak self] c in self?.accept(c) }
        return try await withCheckedThrowingContinuation { done in
            final class Once: @unchecked Sendable { var finished = false }
            let once = Once()
            listener.stateUpdateHandler = { [listener] s in
                guard !once.finished else { return }
                switch s {
                case .ready: once.finished = true; done.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let e): once.finished = true; done.resume(throwing: e)
                case .cancelled: once.finished = true; done.resume(throwing: CancellationError())
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }
    func expect(_ s: String) { queue.sync { state = s } }
    func code(timeout: Double) async throws -> String {
        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in self?.finish(.failure(.timedOut)) }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { c in queue.async { [self] in
                if let answer { c.resume(with: answer.mapError { $0 as Error }) } else { waiter = c }
            } }
        } onCancel: { queue.async { [weak self] in self?.finish(.failure(.declined)) } }
    }
    func stop() { queue.async { [self] in listener.cancel(); open.forEach { $0.cancel() }; open = [] } }

    private func finish(_ r: Result<String, GmailError>) {
        guard answer == nil else { return }
        answer = r; waiter?.resume(with: r.mapError { $0 as Error }); waiter = nil
    }
    private func accept(_ c: NWConnection) {
        guard open.count < 16 else { c.cancel(); return }
        open.append(c); c.start(queue: queue); read(c, Data())
    }
    private func read(_ c: NWConnection, _ soFar: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] d, _, ended, error in
            guard let self else { return }
            let all = soFar + (d ?? Data())
            if let end = all.range(of: Data("\r\n".utf8)) { respond(c, String(decoding: all[..<end.lowerBound], as: UTF8.self)) }
            else if ended || error != nil || all.count > 16_384 { close(c) } else { read(c, all) }
        }
    }
    private func close(_ c: NWConnection) { c.cancel(); open.removeAll { $0 === c } }
    static func parse(_ line: String, state: String) -> Result<String, GmailError>? {
        let p = line.split(separator: " ")
        guard p.count == 3, p[0] == "GET", let u = URLComponents(string: "http://127.0.0.1" + p[1]), u.path == "/" else { return nil }
        func one(_ n: String) -> String? { let m = (u.queryItems ?? []).filter { $0.name == n }; return m.count == 1 ? m[0].value : nil }
        guard let s = one("state"), s == state else { return nil }
        if one("error") != nil { return .failure(.declined) }
        guard let code = one("code"), !code.isEmpty else { return nil }
        return .success(code)
    }
    private func respond(_ c: NWConnection, _ line: String) {
        let r = state.flatMap { Self.parse(line, state: $0) }
        var status = "400 Bad Request", text = "This link is not valid."
        switch r {
        case .success?: status = "200 OK"; text = "You can close this tab and return to Mailroom."
        case .failure?: status = "200 OK"; text = "Sign-in was cancelled. You can close this tab."
        case nil: break
        }
        let html = "<!doctype html><meta charset=utf-8><title>Mailroom</title><body style='background:#22060C;color:#EFE9E4;font:18px system-ui;display:grid;place-items:center;height:90vh'><p>\(text)</p>"
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'\r\nConnection: close\r\n\r\n"
        c.send(content: Data((head + html).utf8), completion: .contentProcessed { [weak self] _ in self?.close(c); if let r { self?.finish(r) } })
    }
}
