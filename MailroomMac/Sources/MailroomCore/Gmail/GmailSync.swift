import Foundation
import Combine

/// Connects one Gmail inbox to one office and keeps it up to date.
@MainActor
public final class GmailSync: ObservableObject {
    public enum Phase: Equatable, Sendable { case off, signingIn, idle, checking, importing(Int, Int), failed(GmailError) }
    @Published public private(set) var phase: Phase = .off
    @Published public private(set) var lastSync: Date?
    public let model: OfficeModel
    private let secrets: SecretStore, session: URLSession
    private let sleep: @Sendable (Double) async throws -> Void
    private let pacer: Pacer
    private var client: GmailClient?
    private var work: Task<Void, Never>?, timer: Task<Void, Never>?, signIn: Task<String, Error>?
    /// Raised by every disconnect, so a slow sign-in or sync can never write into an office that was let go.
    private var generation = 0
    /// Mail dated before this was already in the inbox when the account was connected.
    static let connectedKey = "gmailSince"

    public init(model: OfficeModel, secrets: SecretStore, session: URLSession = JevClient.privateSession(),
                sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) },
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.model = model; self.secrets = secrets; self.session = session; self.sleep = sleep
        pacer = Pacer(now: now, sleep: sleep)
        lastSync = state("gmailLast").flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }
    private func state(_ k: String) -> String? { (try? model.store.state(k)) ?? nil }
    public var account: String? { state("gmailAccount").flatMap { $0.isEmpty ? nil : $0 } }
    public var connected: Bool { state("gmail") == "on" }
    public var busy: Bool { switch phase { case .checking, .importing, .signingIn: return true; default: return false } }
    public var imported: Bool { state("gmailImport") == "done" }
    public static func wasConnected(_ store: Store) -> Bool { (try? store.state("gmailAccount")).flatMap { $0 }?.isEmpty == false }

    private func makeClient(_ g: GoogleGrant, access: String? = nil) -> GmailClient {
        let secrets = self.secrets
        return GmailClient(grant: g, access: access, session: session, sleep: sleep, pacer: pacer) { try secrets.write("google", String(decoding: JSONEncoder().encode($0), as: UTF8.self)) }
    }
    /// The saved client lets an expired sign-in be renewed without choosing the file again.
    public func savedClient() -> GoogleClient? { grant()?.client }
    private func grant() -> GoogleGrant? { ((try? secrets.read("google")) ?? nil).flatMap { try? JSONDecoder().decode(GoogleGrant.self, from: Data($0.utf8)) } }

    /// Keychain is only opened when Gmail was connected before.
    public func restore() {
        guard connected, client == nil else { return }
        guard let g = grant() else { phase = .failed(.signedOut); return }
        client = makeClient(g); phase = .idle; start()
    }

    // MARK: Sign-in
    public func signIn(_ google: GoogleClient, timeout: Double = 300, open: @escaping @MainActor (URL) -> Void) async -> GmailError? {
        guard phase != .signingIn else { return nil }
        let before = phase, era = generation
        // A check that is finishing would overwrite the sign-in state.
        await halt()
        phase = .signingIn
        do {
            let loop = try Loopback()
            defer { loop.stop() }
            let request = SignInRequest(client: google, port: try await loop.start())
            loop.expect(request.state)
            let waiting = Task { try await loop.code(timeout: timeout) }
            signIn = waiting; defer { signIn = nil }
            open(request.url)
            let code = try await waiting.value
            let got = try await GmailClient.exchange(google, request, code: code, session: session)
            let c = makeClient(got.grant, access: got.access)
            let me = try await c.profile()
            guard era == generation else { _ = await c.revoke(); throw GmailError.declined }
            if let account, account.lowercased() != me.email.lowercased() { _ = await c.revoke(); throw GmailError.otherAccount(account) }
            do {
                try secrets.write("google", String(decoding: JSONEncoder().encode(got.grant), as: UTF8.self))
                // The place in history is fixed before importing, so mail arriving meanwhile is not missed.
                try model.store.atomically { s in
                    if account == nil { try s.setState("gmailAccount", me.email); try s.setState("historyId", me.historyId)
                        try s.setState(Self.connectedKey, String(Date().timeIntervalSince1970)); try s.setState("gmailImport", "pending") }
                    try s.setState("gmail", "on")
                }
            } catch { _ = await c.revoke(); try? secrets.remove("google"); throw error }
            client = c; phase = .idle
            return nil
        } catch {
            phase = before
            if client != nil { if case .failed = before {} else { phase = .idle }; start() }
            return error as? GmailError ?? (error is CancellationError ? .declined : .unreadable)
        }
    }
    public func cancelSignIn() { signIn?.cancel() }

    // MARK: Syncing
    /// Checks now, then every two minutes while the app runs.
    public func start() {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }
    private func halt() async {
        timer?.cancel(); timer = nil
        work?.cancel(); await work?.value; work = nil
    }

    public func sync() async {
        guard let client else { return }
        if let work { await work.value; return }
        let era = generation
        let t = Task { await run(client, era) }
        work = t; await t.value; if work == t { work = nil }
    }

    private func run(_ c: GmailClient, _ era: Int) async {
        phase = .checking
        do {
            try await update(c, era)
            if state("gmailImport") == "pending" { try await backfill(c, era) }
            lastSync = Date(); try model.store.setState("gmailLast", String(Date().timeIntervalSince1970))
            phase = .idle
        } catch is CancellationError { if era == generation { phase = .idle } }
        catch { if era == generation { phase = .failed(error as? GmailError ?? .unreadable) } }
    }
    private func fetch(_ c: GmailClient, _ ids: [String], _ era: Int, progress: ((Int, Int) -> Void)? = nil) async throws {
        let new = try model.store.unknown(ids)
        var i = 0
        progress?(0, new.count)
        while i < new.count {
            let part = Array(new[i..<min(i + 20, new.count)])
            let got = try await c.messages(part)
            try Task.checkCancellation()
            guard era == generation else { throw CancellationError() }
            try model.admit(got, holdBefore: state(Self.connectedKey).flatMap(Double.init).map(Date.init(timeIntervalSince1970:)))
            i += part.count
            progress?(i, new.count)
        }
    }
    private func update(_ c: GmailClient, _ era: Int) async throws {
        guard let cursor = state("historyId") else { throw GmailError.unreadable }
        do {
            let (ids, next) = try await c.added(since: cursor)
            try await fetch(c, ids, era)
            // Moved on only once everything up to here is saved.
            guard era == generation else { throw CancellationError() }
            try model.store.setState("historyId", next)
        } catch GmailError.historyExpired {
            // Google forgot our place. Look back to the last good check, with a day to spare.
            let since = state("gmailLast").flatMap(Double.init) ?? state(Self.connectedKey).flatMap(Double.init) ?? Date().timeIntervalSince1970
            let fresh = try await c.profile().historyId
            try await fetch(c, try await c.list(unreadOnly: false, after: Date(timeIntervalSince1970: since - 86400)), era)
            guard era == generation else { throw CancellationError() }
            try model.store.setState("historyId", fresh)
        }
    }
    /// Safe to interrupt: the next run lists again and skips what is already here.
    private func backfill(_ c: GmailClient, _ era: Int) async throws {
        try await fetch(c, try await c.list(unreadOnly: true), era) { [weak self] done, all in self?.phase = .importing(done, all) }
        guard era == generation else { throw CancellationError() }
        try model.store.setState("gmailImport", "done")
    }

    // MARK: Leaving
    /// Returns false when Google could not confirm. The local sign-in is gone either way.
    public func disconnect(erase: Bool) async -> Bool {
        generation += 1
        signIn?.cancel()
        await halt()
        let c = client ?? grant().map { makeClient($0) }
        let confirmed = await c?.revoke() ?? true
        client = nil; phase = .off
        do { try secrets.remove("google"); try model.store.setState("gmail", "off") }
        catch { model.problem = "The sign-in could not be removed from Keychain. \(error)" }
        if erase { await model.eraseMail(); lastSync = nil }
        return confirmed
    }
}
