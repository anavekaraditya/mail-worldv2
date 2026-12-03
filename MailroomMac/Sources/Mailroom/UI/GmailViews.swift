import SwiftUI
import UniformTypeIdentifiers
import MailroomCore

/// Which office is on screen. Demo and real mail live in separate databases.
@MainActor
final class AppSession: ObservableObject {
    let demo: OfficeModel, gmail: GmailSync
    @Published var office: OfficeModel
    /// Opened once, so a page in the user's browser asks for access.
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Built into the app by package-mailroom.sh, so people never handle Google Cloud themselves.
    var builtIn: GoogleClient? = Bundle.main.url(forResource: "google-client", withExtension: "json").flatMap { try? GoogleClient(file: Data(contentsOf: $0)) }
    @Published var signInError: String?
    /// The client to sign in with without asking for a file.
    var ready: GoogleClient? { builtIn ?? (gmail.account != nil ? gmail.savedClient() : nil) }
    func signIn() { signInWith(nil) }
    func signInWith(_ c: GoogleClient?) {
        guard let c = c ?? ready else { return }
        signInError = nil
        Task { signInError = await connect(c)?.message }
    }
    private var wake: NSObjectProtocol?

    init(demo: OfficeModel, gmail: GmailSync) {
        self.demo = demo; self.gmail = gmail
        office = gmail.account != nil ? gmail.model : demo
    }
    static func open() throws -> AppSession {
        let args = CommandLine.arguments
        let folder = args.firstIndex(of: "--data").flatMap { args.count > $0 + 1 ? URL(fileURLWithPath: args[$0 + 1]) : nil }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Mailroom")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let keys = Keychain()
        let demo = try OfficeModel(store: Store(path: folder.appendingPathComponent("demo.sqlite").path), secrets: keys)
        let real = try OfficeModel(store: Store(path: folder.appendingPathComponent("gmail.sqlite").path), isDemo: false, secrets: keys)
        let s = AppSession(demo: demo, gmail: GmailSync(model: real, secrets: keys))
        s.office.restoreJev(); s.gmail.restore()
        demo.restoreSummaries(); real.restoreSummaries()
        s.wake = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak s] _ in
            Task { @MainActor in await s?.gmail.sync() }
        }
        return s
    }
    func show(_ m: OfficeModel) { m.restoreJev(); office = m }
    func connect(_ c: GoogleClient) async -> GmailError? {
        if let e = await gmail.signIn(c, open: { [openURL] in openURL($0) }) { return e }
        do { try gmail.model.adopt(demo) } catch { gmail.model.problem = "Your demo people could not be copied. \(error)" }
        show(gmail.model); gmail.start()
        return nil
    }
    /// Returns a note for the user when Google could not confirm.
    func disconnect(erase: Bool) async {
        let confirmed = await gmail.disconnect(erase: erase)
        if erase { show(demo) }
        if !confirmed { office.problem = "Mailroom forgot your sign-in, but Google could not confirm it. Remove Mailroom at myaccount.google.com/connections to be sure." }
    }
}

struct GmailSettings: View {
    @ObservedObject var app: AppSession
    @ObservedObject var gmail: GmailSync
    var startWith: GmailError? = nil
    @State private var error: String?
    @State private var leaving = false
    @State private var steps = false
    init(app: AppSession, startWith: GmailError? = nil, steps: Bool = false) { self.app = app; gmail = app.gmail; self.startWith = startWith; _steps = State(initialValue: steps) }

    private func small(_ s: String) -> some View { Text(s).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
    private func note(_ s: String) -> some View { small(s) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(title: "Account") {
                if gmail.phase == .signingIn {
                    SettingsRow(title: "Finish signing in to Google in your browser", icon: "safari") {
                        Button("Cancel") { gmail.cancelSignIn() }.buttonStyle(PaperButton(compact: true))
                    }
                } else if gmail.connected, gmail.phase != .failed(.signedOut), gmail.phase != .failed(.missingScope) {
                    SettingsRow(title: gmail.account ?? "Connected", detail: status, icon: "checkmark.circle.fill", tint: .newMail) {
                        Button("Check now") { Task { await gmail.sync() } }.buttonStyle(PaperButton(compact: true)).disabled(gmail.busy)
                    }
                } else {
                    SettingsBlock {
                        if let a = gmail.account { note(gmail.connected ? "The sign-in for \(a) expired. Projects in Google's testing mode expire every 7 days." : "Disconnected. Mail from \(a) is still on this Mac.") }
                        else {
                            note("Mailroom can only read. It cannot send, change or delete anything in Gmail.")
                            note(app.demo.usesJev ? "Once connected, new mail is sent to TypeSafe to be sorted as it arrives. Mail already in your inbox waits for your OK." : "Nothing is sent to TypeSafe until you connect Jev.")
                        }
                        if app.ready != nil { Button(gmail.account == nil ? "Sign in with Google" : "Sign in again") { app.signIn() }.buttonStyle(PaperButton(prominent: true)) }
                        else { Button("Choose Google client file…") { choose() }.buttonStyle(PaperButton(prominent: true)) }
                        // Only for copies of the app built without a Google client.
                        if app.builtIn == nil {
                            Button { steps.toggle() } label: { Label("How to get the file", systemImage: steps ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)) }.buttonStyle(.plain)
                            if steps { guide }
                        }
                    }
                }
                if let e = error ?? app.signInError { RowDivider(); SettingsBlock { ErrorLine(text: e) } }
            }
            if gmail.account != nil {
                SettingsGroup(title: "Office") {
                    if app.office.isDemo {
                        SettingsRow(title: "Showing the demo office", detail: "Your own mail is waiting in its own office.") { Button("Go to my mail") { app.show(gmail.model) }.buttonStyle(PaperButton(compact: true)) }
                    } else {
                        SettingsRow(title: "Showing your mail", detail: "The demo keeps its sample mail apart from yours.") { Button("Visit the demo") { app.show(app.demo) }.buttonStyle(PaperButton(compact: true)) }
                    }
                    RowDivider()
                    SettingsRow(title: gmail.connected ? "Disconnect Gmail" : "Erase mail from this Mac", detail: "Your people stay. Nothing changes in Gmail.") {
                        Button(gmail.connected ? "Disconnect…" : "Erase…") { leaving = true }.buttonStyle(PaperButton(danger: true, compact: true))
                    }
                }
            }
        }
        .onAppear { error = startWith?.message }
        .confirmationDialog("Disconnect Gmail?", isPresented: $leaving) {
            if gmail.connected { Button("Disconnect, keep mail here") { Task { await app.disconnect(erase: false) } } }
            Button("Erase mail from this Mac", role: .destructive) { Task { await app.disconnect(erase: true) } }
        } message: { Text("Your people stay. Nothing changes in Gmail. Erasing also removes where you placed each email, and cannot be undone.") }
    }

    private var status: String {
        switch gmail.phase {
        case .importing(let a, let b): return "Bringing in unread mail, \(a) of \(b). Gmail allows about 75 a minute. You can quit and it will carry on later."
        case .checking: return "Checking for new mail…"
        case .failed(let e): return e.message
        default: return gmail.lastSync.map { "Last checked \($0.formatted(date: .omitted, time: .shortened)). Checks every 2 minutes while Mailroom is open." } ?? "Not checked yet."
        }
    }
    private var guide: some View {
        VStack(alignment: .leading, spacing: 8) {
            small("1. In Google Cloud, create a project and enable the Gmail API.")
            small("2. Under Google Auth Platform, set the audience to External and add your Gmail address as a test user.")
            small("3. Under Clients, create one of type Desktop app and download its JSON file.")
            small("4. Choose that file here. Google will warn that the app is unverified, because it is your own project.")
            Link("Open Google Cloud", destination: URL(string: "https://console.cloud.google.com/auth/clients")!).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.paper)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func choose() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.json]; p.message = "Choose the Desktop app client file you downloaded from Google."
        guard p.runModal() == .OK, let u = p.url else { return }
        error = nil
        do { app.signInWith(try GoogleClient(file: Data(contentsOf: u))) } catch { self.error = (error as? GmailError ?? .badFile).message }
    }
}

/// Older mail waits here until the user decides who may see it.
struct BacklogBar: View {
    @ObservedObject var model: OfficeModel
    @ObservedObject var gmail: GmailSync
    var settings: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(model.held.formatted()) unread \(model.held == 1 ? "email" : "emails") from before you connected").font(.system(size: 13, weight: .semibold))
            Text(model.usesJev ? "Sorting sends them to TypeSafe and costs about \(model.heldCost < 0.01 ? "1 cent or less" : model.heldCost.formatted(.currency(code: "USD")))." : "Connect Jev to sort them, or let \(model.manager.name) hold them.")
                .font(.system(size: 12)).foregroundStyle(Color.soft)
            HStack {
                if model.usesJev { Button("Sort them") { Task { await model.sortHeld() } }.buttonStyle(PaperButton(prominent: true)) }
                else { Button("Connect Jev", action: settings).buttonStyle(PaperButton(prominent: true)) }
                Button("Give to \(model.manager.name)") { model.giveHeldToManager() }.buttonStyle(PaperButton())
            }
        }
        .padding(14).foregroundStyle(Color.paper).inked(12)
        .accessibilityElement(children: .contain)
    }
}

/// Connection trouble and import progress for the real office.
struct GmailBar: View {
    @ObservedObject var gmail: GmailSync
    var app: AppSession? = nil
    var settings: () -> Void
    var body: some View {
        switch gmail.phase {
        case .importing(let a, let b) where b > 0:
            bar { VStack(alignment: .leading, spacing: 6) {
                Text("Bringing in unread mail, \(a.formatted()) of \(b.formatted())").font(.system(size: 13, weight: .semibold))
                ProgressView(value: Double(a), total: Double(b)).tint(Color.newMail).frame(width: 280).accessibilityLabel("Import progress")
            } }
        case .failed(let e):
            bar {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.danger).accessibilityHidden(true)
                Text(e.message).font(.system(size: 13, weight: .semibold))
                if e == .signedOut || e == .missingScope { Button("Sign in again") { if let app, app.ready != nil { app.signIn() } else { settings() } }.buttonStyle(PaperButton(prominent: true)) }
                else { Button("Try again") { Task { await gmail.sync() } }.buttonStyle(PaperButton(prominent: true)) }
            }
        default: EmptyView()
        }
    }
    private func bar<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 12, content: v).padding(12).foregroundStyle(Color.paper).inked(12)
            .accessibilityElement(children: .contain)
    }
}

/// Shown in the demo office until Gmail is connected, so nobody has to find Settings.
struct ConnectButton: View {
    @ObservedObject var app: AppSession
    @ObservedObject var gmail: GmailSync
    var settings: () -> Void
    init(app: AppSession, settings: @escaping () -> Void) { self.app = app; gmail = app.gmail; self.settings = settings }
    var body: some View {
        if gmail.account == nil {
            if gmail.phase == .signingIn { Button("Finish in your browser…") { gmail.cancelSignIn() }.buttonStyle(PaperButton()).help("Click to cancel") }
            else { Button { app.ready != nil ? app.signIn() : settings() } label: { Label("Connect Gmail", systemImage: "envelope.fill") }.buttonStyle(PaperButton(prominent: true)) }
        }
    }
}

/// Sign-in problems from the top bar, which has no room for them.
struct SignInError: View {
    @ObservedObject var app: AppSession
    var body: some View {
        if let e = app.signInError {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.danger).accessibilityHidden(true)
                Text(e).font(.system(size: 13, weight: .semibold))
                Button { app.signInError = nil } label: { Image(systemName: "xmark") }.buttonStyle(IconButton()).accessibilityLabel("Dismiss")
            }.padding(12).foregroundStyle(Color.paper).inked(12)
        }
    }
}
