import SwiftUI
import Combine
import UserNotifications
import MailroomCore

/// What the Go menu asks the open drawer to do. The drawer owns which email is open, so it acts on these.
enum DrawerCommand { case nextMail, previousMail, markDone, search }

/// Ties the office to the rest of macOS: the Dock badge, notifications and the menu bar.
@MainActor
final class MacBridge: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = MacBridge()
    let commands = PassthroughSubject<DrawerCommand, Never>()
    /// New mail across every desk in the office on screen. Drives the Dock badge and the menu bar count.
    @Published private(set) var unseen = 0
    /// Set by a view that can open windows, so a notification can bring the office back after its window closed.
    var openMain: (() -> Void)?

    private weak var app: AppSession?
    private var subscriptions: Set<AnyCancellable> = []
    private var arrived: [String: Int] = [:]
    private var flush: Task<Void, Never>?

    /// Notifications need a real app bundle. `swift run` and the snapshot tool have none, and asking would crash.
    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app") }

    func attach(_ app: AppSession) {
        guard self.app !== app else { return }
        self.app = app; subscriptions = []
        app.$office
            .map { o in o.objectWillChange.receive(on: DispatchQueue.main).map { _ in o }.prepend(o) }
            .switchToLatest()
            .sink { [weak self] o in self?.count(o) }
            .store(in: &subscriptions)
        // Only real mail notifies. Demo mail arrives because the user just asked for it.
        app.gmail.model.landed.receive(on: DispatchQueue.main)
            .sink { [weak self] id in self?.collect(id) }
            .store(in: &subscriptions)
        if canNotify { UNUserNotificationCenter.current().delegate = self }
    }

    private func count(_ o: OfficeModel) {
        // objectWillChange fires before the change lands, so read on the next turn.
        DispatchQueue.main.async { [weak self] in
            let n = o.desks.reduce(0) { $0 + $1.unseen }
            self?.unseen = n
            NSApp.dockTile.badgeLabel = n > 0 ? "\(n)" : nil
        }
    }

    /// Mail lands one letter at a time. Wait for a quiet moment, then send one notification per person.
    private func collect(_ personId: String) {
        arrived[personId, default: 0] += 1
        flush?.cancel()
        flush = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.notify()
        }
    }

    private func notify() {
        let batch = arrived; arrived = [:]
        guard canNotify, !NSApp.isActive, let model = app?.gmail.model else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            guard ok else { return }
            Task { @MainActor in
                for (id, n) in batch {
                    guard let p = model.person(id) else { continue }
                    let fresh = model.mail(for: id).filter { !$0.message.seen && !$0.message.done }.sorted { $0.message.date > $1.message.date }
                    guard !fresh.isEmpty else { continue }
                    let c = UNMutableNotificationContent()
                    c.title = "\(n) new for \(p.name)"
                    c.subtitle = p.isManager ? "Needs a desk" : p.category
                    c.body = fresh.prefix(2).map { $0.message.subject.isEmpty ? "(no subject)" : $0.message.subject }.joined(separator: "\n")
                    c.sound = .default
                    c.threadIdentifier = id
                    c.userInfo = ["person": id]
                    try? await center.add(UNNotificationRequest(identifier: "desk-\(id)", content: c, trigger: nil))
                }
            }
        }
    }

    /// Brings the office forward with one person's drawer open.
    func show(_ personId: String?) {
        guard let app else { return }
        if let personId, app.office.person(personId) == nil, app.gmail.model.person(personId) != nil { app.show(app.gmail.model) }
        openMain?()
        NSApp.activate()
        if let personId { app.office.selected = personId }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.content.userInfo["person"] as? String
        await MainActor.run { show(id) }
    }
}

/// The Go menu: move between desks and through the mail in the open drawer.
struct GoMenu: View {
    @ObservedObject var app: AppSession
    var body: some View {
        let o = app.office, desks = o.desks, i = desks.firstIndex { $0.person.id == o.selected }
        Button("Next Person") { o.selected = desks[i.map { ($0 + 1) % desks.count } ?? 0].person.id }
            .keyboardShortcut("]").disabled(desks.isEmpty)
        Button("Previous Person") { o.selected = desks[i.map { ($0 + desks.count - 1) % desks.count } ?? desks.count - 1].person.id }
            .keyboardShortcut("[").disabled(desks.isEmpty)
        Button("Close Desk") { o.selected = nil }.keyboardShortcut(".").disabled(o.selected == nil)
        Divider()
        ForEach(Array(desks.prefix(9).enumerated()), id: \.element.person.id) { n, d in
            Button(d.unseen > 0 ? "\(d.person.name) (\(d.unseen) new)" : d.person.name) { o.selected = d.person.id }
                .keyboardShortcut(KeyEquivalent(Character("\(n + 1)")))
        }
        Divider()
        let bus = MacBridge.shared.commands
        Group {
            Button("Next Email") { bus.send(.nextMail) }.keyboardShortcut("j")
            Button("Previous Email") { bus.send(.previousMail) }.keyboardShortcut("k")
            Button("Mark Done") { bus.send(.markDone) }.keyboardShortcut("e")
        }.disabled(o.selected == nil)
    }
}

struct SearchCommand: View {
    @ObservedObject var app: AppSession
    var body: some View {
        Button("Search This Desk") { MacBridge.shared.commands.send(.search) }.keyboardShortcut("f").disabled(app.office.selected == nil)
    }
}

/// Who has new mail, from the menu bar, without keeping the office open.
struct MenuBarMenu: View {
    @ObservedObject var app: AppSession
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        let desks = app.office.desks, fresh = desks.filter { $0.unseen > 0 }
        Text(fresh.isEmpty ? "No new mail" : "\(fresh.reduce(0) { $0 + $1.unseen }) new\(app.office.isDemo ? " (demo)" : "")")
        if !fresh.isEmpty {
            ForEach(fresh, id: \.person.id) { d in
                Button("\(d.person.name): \(d.unseen) new") { open(d.person.id) }
            }
        }
        Divider()
        Button("Open Mailroom") { open(nil) }
        Button("Check for New Mail") { Task { await app.gmail.sync() } }.disabled(!app.gmail.connected)
        Divider()
        Button("Quit Mailroom") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
    private func open(_ id: String?) {
        MacBridge.shared.openMain = { openWindow(id: "main") }
        MacBridge.shared.show(id)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var bridge = MacBridge.shared
    var body: some View {
        Image(systemName: bridge.unseen > 0 ? "tray.full.fill" : "tray")
        if bridge.unseen > 0 { Text("\(bridge.unseen)") }
    }
}

/// The first time someone opens Mailroom, says what they are looking at and what to do first.
struct WelcomeCard: View {
    @ObservedObject var model: OfficeModel
    var add: () -> Void
    var close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The pixel face is for short labels. A sentence reads better in the system font.
            Text("Welcome to your mailroom").font(.system(size: 18, weight: .bold, design: .rounded))
            VStack(alignment: .leading, spacing: 6) {
                tip("lightbulb.fill", "Each person looks after one kind of mail. A lit desk has new mail. Click it to read.")
                tip("person.badge.plus", "Make people for the mail you get with New person (⌘N), or click an empty desk.")
                tip("envelope.fill", "Connect Gmail to sort your real inbox. Mailroom only reads it and never changes it.")
            }
            HStack(spacing: 8) {
                Button("Deliver demo mail") { close(); Task { await model.deliverDemo() } }.buttonStyle(PaperButton(prominent: true))
                Button("New person") { close(); add() }.buttonStyle(PaperButton())
                Spacer()
                Button("Got it", action: close).buttonStyle(PaperButton()).keyboardShortcut(.cancelAction)
            }.padding(.top, 4)
        }
        .padding(16).frame(width: 420).foregroundStyle(Color.paper)
        .inked(14)
        .accessibilityElement(children: .contain).accessibilityLabel("Welcome")
    }
    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(Color.newMail).frame(width: 16).accessibilityHidden(true)
            Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
