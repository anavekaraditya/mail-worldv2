import SwiftUI
import SpriteKit
import MailroomCore

struct TopBar: View {
    @ObservedObject var model: OfficeModel
    var add: () -> Void
    @Binding var showPeople: Bool
    var settings: (SettingsView.Tab) -> Void = { _ in }
    var app: AppSession? = nil
    var body: some View {
        HStack(spacing: 10) {
            Text("MAILROOM").font(.title(14)).kerning(1.2)
            if model.isDemo {
                Text("DEMO").font(.label(10)).kerning(0.8).foregroundStyle(Color.soft)
                    .padding(.horizontal, 6).frame(height: 18).overlay(Capsule().strokeBorder(Color.edge, lineWidth: 1.5))
                    .help("Sample mail. Connect Gmail to see your own.")
            }
            Rectangle().fill(Color.edge).frame(width: 1.5, height: 18).padding(.horizontal, 2).accessibilityHidden(true)
            statusLine
            Spacer(minLength: 12)
            if !model.unsorted.isEmpty {
                Button { model.selected = model.manager.id } label: {
                    HStack(spacing: 6) { Image(systemName: "tray.full").foregroundStyle(Color.soft); Text("\(model.unsorted.count.formatted()) unsorted") }
                }
                .buttonStyle(QuietPill()).help("Mail with no clear desk waits with \(model.manager.name)")
            }
            if model.isDemo, let app { ConnectButton(app: app) { settings(.gmail) } }
            HStack(spacing: 2) {
                if model.isDemo { tool("tray.and.arrow.down", "Deliver demo mail") { Task { await model.deliverDemo() } }.disabled(model.sorting) }
                tool("person.2", "People") { showPeople.toggle() }
                    .popover(isPresented: $showPeople, arrowEdge: .bottom) { PeopleList(model: model, add: add) { showPeople = false } }
                tool("plus", "New person", shortcut: "⌘N", action: add).keyboardShortcut("n")
                tool("gearshape", "Settings", shortcut: "⌘,") { settings(.general) }.keyboardShortcut(",")
            }
            .padding(2).background(Color.well, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.edge, lineWidth: 1))
        }
        .padding(.horizontal, 14).frame(height: 52).foregroundStyle(Color.paper)
        .inked(14)
    }

    private func tool(_ icon: String, _ name: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
            .buttonStyle(IconButton()).help(shortcut.map { "\(name) (\($0))" } ?? name).accessibilityLabel(name)
    }

    private var statusLine: some View {
        HStack(spacing: 7) {
            if model.sorting { ProgressView().controlSize(.mini).tint(Color.paper).accessibilityHidden(true) }
            else { Circle().fill(unseen > 0 ? Color.newMail : Color.soft.opacity(0.5)).frame(width: 7, height: 7).accessibilityHidden(true) }
            Text(status).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.soft).lineLimit(1).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
    private var unseen: Int { model.desks.reduce(0) { $0 + $1.unseen } }
    private var status: String {
        // Large first imports take minutes with Jev, so say how many are left.
        if model.sorting { return model.waiting > 1 ? "Sorting · \(model.waiting.formatted()) left" : "Sorting…" }
        if model.waiting > 0 { return "\(model.waiting.formatted()) waiting to sort" }
        if model.letters.isEmpty && model.held > 0 { return "Older mail is waiting" }
        return unseen == 0 ? "All caught up" : "\(unseen.formatted()) new"
    }
}

/// Keyboard and VoiceOver route to every desk in the room.
struct PeopleList: View {
    @ObservedObject var model: OfficeModel
    var add: () -> Void
    var close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.desks, id: \.person.id) { d in
                Button { model.selected = d.person.id; close() } label: {
                    HStack(spacing: 10) {
                        Portrait(look: d.person.look, size: 38)
                        VStack(alignment: .leading) { Text(d.person.name).font(.system(size: 13, weight: .semibold)); Text(d.person.category).font(.system(size: 12)).foregroundStyle(Color.soft) }.lineLimit(1)
                        Spacer()
                        Text(d.unseen > 0 ? "\(d.unseen) new" : d.open > 0 ? "\(d.open) open" : "Clear").font(.system(size: 12, weight: d.unseen > 0 ? .bold : .regular)).foregroundStyle(d.unseen > 0 ? Color.newMail : .soft)
                    }.padding(.horizontal, 12).padding(.vertical, 7).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Button { close(); add() } label: { Label("New person", systemImage: "plus").frame(maxWidth: .infinity) }.buttonStyle(PaperButton()).padding(12)
        }
        .padding(.top, 8).frame(width: 290).foregroundStyle(Color.paper).background(Color.panel).environment(\.colorScheme, .dark)
    }
}

struct NoticeBar: View {
    @ObservedObject var model: OfficeModel
    let notice: Notice
    var body: some View {
        HStack(spacing: 12) {
            Text(notice.text).font(.system(size: 13, weight: .medium))
            switch notice.action {
            case .none: EmptyView()
            case .undo: Button("Undo") { model.undo() }.buttonStyle(PaperButton(prominent: true)).keyboardShortcut("z")
            case .resort: Button("Check now") { Task { await model.resortUnsorted() } }.buttonStyle(PaperButton(prominent: true))
            }
            Button { model.notice = nil } label: { Image(systemName: "xmark") }.buttonStyle(IconButton()).accessibilityLabel("Dismiss")
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8).foregroundStyle(Color.paper)
        .inked(12)
        .accessibilityElement(children: .contain)
    }
}

struct OfficeView: View {
    private struct Draft: Identifiable { let id = UUID(); let person: Person? }
    /// Where the opening is: covering the room, stepping into it, or gone.
    enum Entrance { case covered, entering, open }
    @ObservedObject var model: OfficeModel
    var app: AppSession? = nil
    var entrance: Entrance = .open
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var scene = OfficeScene(size: CGSize(width: 1280, height: 800))
    @State private var draft: Draft?
    @State private var showPeople = false
    /// Settings is open on this tab.
    @State private var settingsTab: SettingsView.Tab?
    @State private var opened: String?
    @AppStorage("welcomed") private var welcomed = false

    var body: some View {
        let person = model.person(model.selected)
        let reading = person.flatMap { p in opened.flatMap { id in model.mail(for: p.id).first { $0.id == id } } }
        ZStack(alignment: .topTrailing) {
            OfficeCanvas(scene: scene).ignoresSafeArea()
                .accessibilityLabel("Office").accessibilityHint("Use the People button to reach each desk")
            if reading != nil {
                // Dims the room behind the email. Clicking it closes the email; the desk's list stays bright and usable.
                Color.black.opacity(0.35).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { opened = nil }
                    .accessibilityHidden(true).transition(.opacity)
            }
            VStack(alignment: .trailing, spacing: 12) {
                TopBar(model: model, add: { draft = Draft(person: nil) }, showPeople: $showPeople, settings: { settingsTab = $0 }, app: app)
                if let p = person {
                    MailDrawer(model: model, person: p, opened: $opened, edit: { draft = Draft(person: $0) }).id(p.id)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                } else { Spacer(minLength: 0) }
            }.padding(14).modifier(Arrives(covered: entrance == .covered, from: -10))
            if let p = person, let l = reading {
                // Centred in the room, clear of the desk's list on the right.
                MailReader(model: model, person: p, letter: l) { opened = nil }
                    .padding(.leading, 28).padding(.trailing, 442).padding(.top, 80).padding(.bottom, 28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
            VStack(alignment: .leading, spacing: 10) {
                if !welcomed && model.isDemo && model.selected == nil {
                    WelcomeCard(model: model, add: { draft = Draft(person: nil) }) { welcomed = true }.transition(.opacity)
                }
                if let g = app?.gmail, !model.isDemo {
                    GmailBar(gmail: g, app: app) { settingsTab = .gmail }
                    if model.held > 0 { BacklogBar(model: model, gmail: g) { settingsTab = .sorting } }
                }
                if let app { SignInError(app: app) }
                if let i = model.sortIssue { IssueBar(model: model, issue: i) { settingsTab = .sorting } }
                if let n = model.notice {
                    NoticeBar(model: model, notice: n)
                        .task(id: n) { try? await Task.sleep(for: .seconds(n.action == .none ? 4 : 10)); if !Task.isCancelled, model.notice == n { model.notice = nil } }
                }
            }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .modifier(Arrives(covered: entrance == .covered, from: 10))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.selected)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: reading == nil)
        .sheet(item: $draft) { PersonEditor(model: model, person: $0.person) }
        .sheet(item: $settingsTab) { SettingsView(model: model, app: app, tab: $0) }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) { Button("OK") {} } message: { Text(model.problem ?? "") }
        .onAppear {
            scene.calm = reduceMotion || reduceTransparency
            scene.onSelect = { model.selected = $0 }
            scene.onBackground = { model.selected = nil }
            scene.onEmptyDesk = { model.selected = nil; draft = Draft(person: nil) }
            scene.apply(model.desks)
            if entrance == .covered { scene.park() }
        }
        .onChange(of: entrance) { _, e in if e != .covered { scene.arrive(over: Splash.Clock.leave) } }
        .task { await model.seedDemo(); await model.sortWaiting() }
        // After every change has landed. onChange could miss a quick second update and leave a desk stale.
        .onReceive(model.objectWillChange.receive(on: DispatchQueue.main)) { scene.apply(model.desks) }
        .onReceive(model.landed) { scene.deliver(to: $0) }
        .onChange(of: model.deliveries) { scene.openDoor() }
        .onChange(of: model.selected) { opened = nil; if let s = model.selected { scene.show(s, inset: 414); scene.focus(s) } else { scene.recenter() } }
        .onChange(of: reduceMotion) { scene.calm = reduceMotion || reduceTransparency }
    }
}

/// The bars and cards come in once the room has nearly settled, after the opening.
private struct Arrives: ViewModifier {
    var covered: Bool, from: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.opacity(covered ? 0 : 1).offset(y: covered && !reduceMotion ? from : 0)
            .animation(.easeOut(duration: reduceMotion ? 0.2 : 0.4).delay(reduceMotion ? 0 : 0.45), value: covered)
    }
}
