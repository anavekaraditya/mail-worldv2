import SwiftUI
import MailroomCore

@main
enum Launcher {
    @MainActor static func main() {
        DisplayFont.register()
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
            _ = NSApplication.shared
            let dir = CommandLine.arguments[i + 1]
            // SwiftUI layout needs a running app, so render from inside one and leave.
            Task { @MainActor in await Snapshot.run(dir); exit(0) }
            NSApplication.shared.run()
        } else if let i = CommandLine.arguments.firstIndex(of: "--snapshot-check"), CommandLine.arguments.count > i + 1 {
            _ = NSApplication.shared
            let dir = CommandLine.arguments[i + 1]
            Task { @MainActor in exit(await SnapshotCheck.run(dir) ? 0 : 1) }
            NSApplication.shared.run()
        } else if let i = CommandLine.arguments.firstIndex(of: "--iconset"), CommandLine.arguments.count > i + 1 {
            let args = CommandLine.arguments, art = args.firstIndex(of: "--from").flatMap { args.count > $0 + 1 ? URL(fileURLWithPath: args[$0 + 1]) : nil }
            do { try Logo.iconset(URL(fileURLWithPath: args[i + 1]), from: art); exit(0) } catch { print(error); exit(1) }
        } else if CommandLine.arguments.contains("--selftest") {
            _ = NSApplication.shared
            NSApplication.shared.setActivationPolicy(.accessory)
            Task { @MainActor in exit(await SelfTest.run() ? 0 : 1) }
            NSApplication.shared.run()
        } else { MailroomApp.main() }
    }
}

struct MailroomApp: App {
    @State private var session = Result { try AppSession.open() }
    @AppStorage("menuBar") private var menuBar = true
    init() { NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.activate() }
    var body: some Scene {
        Window("Mailroom", id: "main") {
            switch session {
            case .success(let s): RootView(app: s).frame(minWidth: 960, minHeight: 640)
            case .failure(let e):
                VStack(spacing: 12) { Text("Mailroom could not open its data.").font(.title2.bold()); Text(verbatim: "\(e)").textSelection(.enabled); Button("Try again") { session = Result { try AppSession.open() } } }
                    .padding(40).frame(minWidth: 960, minHeight: 640)
            }
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandMenu("Office") { if case .success(let s) = session { OfficeMenu(app: s) } }
            CommandMenu("Go") { if case .success(let s) = session { GoMenu(app: s) } }
            // The standard Find menu claims ⌘F, ⌘E and ⌘J. Mailroom has no documents to find in, so those keys go to the office.
            CommandGroup(replacing: .textEditing) { if case .success(let s) = session { SearchCommand(app: s) } }
        }
        MenuBarExtra(isInserted: Binding(get: { menuBar && (try? session.get()) != nil }, set: { menuBar = $0 })) {
            if case .success(let s) = session { MenuBarMenu(app: s) }
        } label: { MenuBarLabel() }
    }
}

struct RootView: View {
    @ObservedObject var app: AppSession
    @State private var splash: Bool
    @State private var entrance: OfficeView.Entrance
    @Environment(\.openWindow) private var openWindow
    init(app: AppSession, splash: Bool = true) {
        self.app = app
        _splash = State(initialValue: splash); _entrance = State(initialValue: splash ? .covered : .open)
    }
    var body: some View {
        ZStack {
            OfficeView(model: app.office, app: app, entrance: entrance).id(ObjectIdentifier(app.office))
            if splash {
                Splash(leaving: { entrance = .entering }, done: { splash = false; entrance = .open }).transition(.identity)
            }
        }
        .onAppear { MacBridge.shared.attach(app); MacBridge.shared.openMain = { openWindow(id: "main") } }
    }
}

struct OfficeMenu: View {
    @ObservedObject var app: AppSession
    var body: some View {
        Button("Check for New Mail") { Task { await app.gmail.sync() } }.keyboardShortcut("r").disabled(!app.gmail.connected)
        if app.gmail.account != nil {
            if app.office.isDemo { Button("Go to My Mail") { app.show(app.gmail.model) } } else { Button("Visit the Demo Office") { app.show(app.demo) } }
        }
        if app.office.isDemo {
            Divider()
            Button("Deliver Demo Mail") { Task { await app.demo.deliverDemo() } }.keyboardShortcut("d")
            Button("Reset Demo…") {
                let a = NSAlert(); a.messageText = "Reset the demo office?"; a.informativeText = "People you made and where you placed demo mail will be erased."
                a.addButton(withTitle: "Reset"); a.addButton(withTitle: "Cancel")
                if a.runModal() == .alertFirstButtonReturn { Task { await app.demo.resetDemo() } }
            }
        }
    }
}
