import SwiftUI
import SpriteKit
import MailroomCore

struct TopBar: View {
    @ObservedObject var model: OfficeModel
    var add: () -> Void
    @Binding var showPeople: Bool
    var settings: () -> Void = {}
    var app: AppSession? = nil
    var body: some View {
        HStack(spacing: 8) {
            Text("MAILROOM").font(.title(14)).kerning(1.2)
            Text(status).font(.system(size: 13)).foregroundStyle(Color.soft).padding(.leading, 6).lineLimit(1)
            Spacer(minLength: 12)
            if !model.unsorted.isEmpty {
                Button { model.selected = model.manager.id } label: { Label("\(model.unsorted.count) unsorted", systemImage: "tray.full.fill") }.buttonStyle(PaperButton())
            }
            if model.isDemo, let app { ConnectButton(app: app, settings: settings) }
            if model.isDemo { Button("Deliver demo mail") { Task { await model.deliverDemo() } }.buttonStyle(PaperButton()).disabled(model.sorting) }
            Button { showPeople.toggle() } label: { Label("People", systemImage: "person.2.fill") }.buttonStyle(PaperButton())
                .popover(isPresented: $showPeople, arrowEdge: .bottom) { PeopleList(model: model, add: add) { showPeople = false } }
            Button(action: settings) { Image(systemName: "gearshape.fill") }.buttonStyle(IconButton()).help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
            Button(action: add) { Label("New person", systemImage: "plus") }.buttonStyle(PaperButton(prominent: !(model.isDemo && app?.gmail.account == nil))).keyboardShortcut("n")
        }
        .padding(.horizontal, 14).frame(height: 52).foregroundStyle(Color.paper)
        .inked(14)
    }
    private var status: String {
        // Large first imports take minutes with Jev, so say how many are left.
        if model.sorting { return model.waiting > 1 ? "Sorting, \(model.waiting.formatted()) left" : "Sorting…" }
        if model.waiting > 0 { return "\(model.waiting) waiting to be sorted" }
        let n = model.desks.reduce(0) { $0 + $1.unseen }
        let how = model.usesJev ? "sorted by Jev" : nil
        if model.letters.isEmpty && model.held > 0 { return "Older mail is waiting for you" }
        return ([n == 0 ? "All read" : "\(n) new", model.isDemo ? "demo mail" : nil, how].compactMap { $0 }.joined(separator: ", "))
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
    @ObservedObject var model: OfficeModel
    var app: AppSession? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var scene = OfficeScene(size: CGSize(width: 1280, height: 800))
    @State private var draft: Draft?
    @State private var showPeople = false
    @State private var showSettings = false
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
                TopBar(model: model, add: { draft = Draft(person: nil) }, showPeople: $showPeople, settings: { showSettings = true }, app: app)
                if let p = person {
                    MailDrawer(model: model, person: p, opened: $opened, edit: { draft = Draft(person: $0) }).id(p.id)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                } else { Spacer(minLength: 0) }
            }.padding(14)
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
                    GmailBar(gmail: g, app: app) { showSettings = true }
                    if model.held > 0 { BacklogBar(model: model, gmail: g) { showSettings = true } }
                }
                if let app { SignInError(app: app) }
                if let i = model.sortIssue { IssueBar(model: model, issue: i) { showSettings = true } }
                if let n = model.notice {
                    NoticeBar(model: model, notice: n)
                        .task(id: n) { try? await Task.sleep(for: .seconds(n.action == .none ? 4 : 10)); if !Task.isCancelled, model.notice == n { model.notice = nil } }
                }
            }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.selected)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: reading == nil)
        .sheet(item: $draft) { PersonEditor(model: model, person: $0.person) }
        .sheet(isPresented: $showSettings) { SettingsView(model: model, app: app) }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) { Button("OK") {} } message: { Text(model.problem ?? "") }
        .onAppear {
            scene.calm = reduceMotion || reduceTransparency
            scene.onSelect = { model.selected = $0 }
            scene.onBackground = { model.selected = nil }
            scene.apply(model.desks)
        }
        .task { await model.seedDemo(); await model.sortWaiting() }
        // After every change has landed. onChange could miss a quick second update and leave a desk stale.
        .onReceive(model.objectWillChange.receive(on: DispatchQueue.main)) { scene.apply(model.desks) }
        .onReceive(model.landed) { scene.deliver(to: $0) }
        .onChange(of: model.deliveries) { scene.openDoor() }
        .onChange(of: model.selected) { opened = nil; if let s = model.selected { scene.show(s, inset: 414); scene.focus(s) } else { scene.recenter() } }
        .onChange(of: reduceMotion) { scene.calm = reduceMotion || reduceTransparency }
    }
}
