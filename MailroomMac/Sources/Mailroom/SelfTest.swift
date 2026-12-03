import AppKit
import SwiftUI
import SpriteKit
import MailroomCore

/// Behaves as focused without taking focus from whatever the user is doing.
private final class TestWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    /// Real mouse and keyboard input reaching this window is counted and dropped, so it cannot skew results.
    var own = false, outside: [String] = []
    override func sendEvent(_ e: NSEvent) {
        let input: [NSEvent.EventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .scrollWheel, .magnify, .keyDown, .keyUp]
        if input.contains(e.type) && !own { outside.append("\(e.type.rawValue)"); return }
        super.sendEvent(e)
    }
    func deliver(_ e: NSEvent) { own = true; sendEvent(e); own = false }
}

/// `Mailroom --selftest`: sends real mouse and key events to the app's own window and checks saved results.
/// Uses a temporary database and touches no other app.
@MainActor
enum SelfTest {
    private static var failures = 0
    private static var scene: OfficeScene?, window: NSWindow?, lastFrames = 0
    private static func check(_ name: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", name); let f = scene?.frames ?? 0; if !ok { failures += 1; print("  visible:", window?.occlusionState.contains(.visible) ?? false, "frames since last check:", f - lastFrames, "outside input:", (window as? TestWindow)?.outside ?? []) }; lastFrames = f }
    private static func wait(_ s: Double = 0.4) async { try? await Task.sleep(for: .seconds(s)) }
    private static func mouse(_ w: NSWindow, _ type: NSEvent.EventType, _ p: CGPoint) {
        if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { send(w, e) }
    }
    private static func send(_ w: NSWindow, _ e: NSEvent) { if let t = w as? TestWindow { t.deliver(e) } else { w.sendEvent(e) } }
    private static func click(_ w: NSWindow, _ p: CGPoint) async {
        // Text fields track the mouse inside mouseDown, so their mouse-up must already be queued.
        let hit = w.contentView?.hitTest(p)
        if hit is NSText || hit is NSTextField, let up = NSEvent.mouseEvent(with: .leftMouseUp, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0) {
            NSApp.postEvent(up, atStart: false); mouse(w, .leftMouseDown, p); await wait(); return
        }
        mouse(w, .leftMouseDown, p); await wait(0.08); mouse(w, .leftMouseUp, p); await wait() }
    private static func key(_ w: NSWindow, _ s: String, _ code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) async {
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) { if !(t == .keyDown && flags.contains(.command) && w.performKeyEquivalent(with: e)) { send(w, e) } }
        }
        await wait(0.05)
    }
    private static func find<T: NSView>(_ type: T.Type, in v: NSView?) -> T? {
        guard let v else { return nil }
        if let t = v as? T { return t }
        for s in v.subviews { if let t = find(type, in: s) { return t } }
        return nil
    }
    /// Positions come from the top-left, as they read on screen.
    private static func at(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: w.contentView!.bounds.height - y) }

    /// The bar hugs the bottom edge; its buttons sit just above its padding.
    private static func backlogY(_ w: NSWindow) -> CGFloat { w.contentView!.bounds.height - 22 - 14 - 16 }

    static func run() async -> Bool {
        let path = NSTemporaryDirectory() + "mailroom-selftest-\(UUID().uuidString).sqlite"
        let sharedKeys = MemorySecrets()
        guard let m = try? OfficeModel(store: Store(path: path), secrets: sharedKeys, makeClient: FakeJev.client) else { print("FAIL open"); return false }
        let realPath = path + "-real"
        guard let real = try? OfficeModel(store: Store(path: realPath), isDemo: false, secrets: sharedKeys, makeClient: FakeJev.client) else { print("FAIL open"); return false }
        let app = AppSession(demo: m, gmail: GmailSync(model: real, secrets: sharedKeys, session: FakeGoogle.session)); app.openURL = FakeGoogle.approve; app.builtIn = FakeGoogle.client
        UserDefaults.standard.set(true, forKey: "welcomed")  // The welcome card would cover desks the test clicks.

        // The opening hands over to the room: the room waits farther back, comes in while the opening steps into it, and settles where it always opens.
        UserDefaults.standard.set(0.0, forKey: "openedAt")  // The full opening, not the shorter one for a second launch.
        let o = TestWindow(contentRect: CGRect(x: 80, y: 80, width: 1280, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
        o.contentView = NSHostingView(rootView: RootView(app: app))
        o.orderFrontRegardless(); await wait(0.8)
        if let room = (find(SKView.self, in: o.contentView)?.scene as? OfficeScene) {
            let home: CGFloat = 1.2, far = home * OfficeScene.farther
            check("room waits farther back under the opening", abs(room.viewScale - far) < 0.01)
            await wait(Splash.Clock.full + 0.3 - 0.8 + Splash.Clock.leave * 0.4)
            check("room comes in as the opening leaves", room.viewScale < far - 0.02 && room.viewScale > home + 0.001)
            await wait(Splash.Clock.leave + 0.5)
            check("room settles at its usual framing", abs(room.viewScale - home) < 0.001)
        } else { check("opening shows the room", false) }
        o.orderOut(nil); o.contentView = nil
        let w = TestWindow(contentRect: CGRect(x: 80, y: 80, width: 1280, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: RootView(app: app, splash: false))
        w.orderFrontRegardless(); await wait(2)
        guard let view = find(SKView.self, in: w.contentView), let scene = view.scene as? OfficeScene else { print("FAIL no scene"); return false }
        self.scene = scene; self.window = w
        func at(_ p: CGPoint) -> CGPoint { view.convert(scene.convertPoint(toView: p), to: nil) }
        check("demo seeded and fully sorted", m.letters.count == 12 && m.waiting == 0)

        // Room
        let start = scene.playerTile
        await click(w, at(scene.spot(Tile(16, 9)))); await wait(2.5)
        check("click floor walks there", scene.playerTile == Tile(16, 9) && start != Tile(16, 9))
        w.makeFirstResponder(view); let k0 = scene.playerTile; await key(w, "a", 0); await wait(1.2)
        print("  key walk:", k0, "->", scene.playerTile, "first responder:", w.firstResponder === view, "app active:", NSApp.isActive)
        check("keyboard walks one tile", scene.playerTile == Tile(16, 10))
        let c0 = scene.viewCenter, d0 = at(scene.spot(Tile(16, 11)))
        mouse(w, .leftMouseDown, d0); await wait(0.05)
        for i in 1...4 { mouse(w, .leftMouseDragged, CGPoint(x: d0.x - CGFloat(i) * 20, y: d0.y)); await wait(0.05) }
        mouse(w, .leftMouseUp, CGPoint(x: d0.x - 80, y: d0.y)); await wait()
        check("drag pans", scene.viewCenter != c0)
        check("drag does not walk", scene.playerTile == Tile(16, 10))
        let z = scene.viewScale; w.makeFirstResponder(view); await key(w, "-", 27); check("zoom key", scene.viewScale != z)
        await key(w, "0", 29); await wait(0.8); check("reset view key", abs(scene.viewScale - z) < 0.01)
        for p in m.people {
            m.selected = nil; await wait(0.7)
            let q = scene.spot(p.id).map(at) ?? .zero
            await click(w, q)
            if m.selected != p.id { print("  clicked", q, "hit", type(of: w.contentView!.hitTest(q) ?? NSView()), "selected", m.person(m.selected)?.name ?? "none") }
            check("click selects \(p.name)", m.selected == p.id)
        }
        await wait(0.8); w.makeFirstResponder(view); await key(w, "\u{1b}", 53); await wait()
        check("escape closes drawer", m.selected == nil)

        // Dock badge and the Go menu's email commands, which reach the open drawer.
        let total = m.desks.reduce(0) { $0 + $1.unseen }
        check("Dock badge counts new mail", NSApp.dockTile.badgeLabel == (total > 0 ? "\(total)" : nil))
        m.selected = m.manager.id; await wait(0.8)
        let maras = m.mail(for: m.manager.id).filter { !$0.message.done }
        MacBridge.shared.commands.send(.nextMail); await wait()
        check("next email opens the first one and reads it", m.letters.first { $0.id == maras.first?.id }?.message.seen == true)
        MacBridge.shared.commands.send(.nextMail); await wait()
        check("next email moves down the list", maras.count < 2 || m.letters.first { $0.id == maras[1].id }?.message.seen == true)
        MacBridge.shared.commands.send(.markDone); await wait()
        check("mark done finishes the open email", maras.count < 2 || m.letters.first { $0.id == maras[1].id }?.message.done == true)
        m.setDone(m.letters.filter { $0.id == maras[1].id }, false); await wait()
        check("Dock badge follows reading", NSApp.dockTile.badgeLabel == { let n = m.desks.reduce(0) { $0 + $1.unseen }; return n > 0 ? "\(n)" : nil }())
        m.selected = nil; await wait(0.7)

        // Brightness must mean new mail, wherever the desk is. Mara's desk is in the doorway light.
        func rule() -> Bool { m.desks.allSatisfy { d in scene.lighting(d.person.id).map { $0.spot == (d.unseen > 0) && ($0.dim == 0) == (d.unseen > 0) } ?? false } }
        check("room matches saved mail at every desk", rule() && m.desks.contains { $0.unseen > 0 } && m.desks.contains { $0.unseen == 0 })
        let hers = m.mail(for: m.manager.id).map(\.id), unread = m.mail(for: m.manager.id).filter { !$0.message.seen }.map(\.id)
        m.markSeen(hers); await wait()
        check("reading her mail turns off Mara's light", rule() && scene.lighting(m.manager.id)?.spot == false)
        for id in unread { try? m.store.setSeen(id, false) }; try? m.reload(); await wait()
        check("new mail turns it back on", rule() && scene.lighting(m.manager.id)?.spot == true)

        // Mail flies in from the door and the desk only counts it on landing.
        let before = m.desks.reduce(0) { $0 + $1.unseen }
        for _ in 0..<5 { await m.deliverDemo() }
        await wait(0.5)
        let flying = scene.inAir, shownEarly = scene.shownUnseen
        if let dir = ProcessInfo.processInfo.environment["MAILROOM_FRAMES"], let i = view.texture(from: scene)?.cgImage() {
            try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/flight.png"))
        }
        check("envelopes fly in", flying > 0 && shownEarly < before + 5)
        for _ in 0..<40 where scene.inAir > 0 { await wait(0.2) }
        check("every envelope lands and desks match saved mail", scene.inAir == 0 && scene.shownUnseen == m.desks.reduce(0) { $0 + $1.unseen } && rule())

        // Create a person through the sheet. New person is the third button in the top bar's tool group.
        await wait(0.6)
        await click(w, self.at(w, 1200, 40)); await wait(0.9)
        if let s = w.attachedSheet {
            check("New person opens sheet", true)
            await click(s, self.at(s, 730, 586))
            check("blank person is refused", w.attachedSheet != nil && m.workers.count == 4)
            await click(s, self.at(s, 500, 108))
            for ch in "Otto" { await key(s, String(ch)) }
            await click(s, self.at(s, 340, 292)); await click(s, self.at(s, 750, 586)); await wait(0.8)
            check("sheet closed after save", w.attachedSheet == nil)
            check("Otto saved with Travel", m.workers.contains { $0.name == "Otto" && $0.category == "Travel" })
        } else { check("New person opens sheet", false) }

        // Mail
        let n = m.letters.count
        await m.deliverDemo(); await wait()
        check("demo delivery arrives", m.letters.count == n + 1)
        if let fin = m.workers.first(where: { $0.name == "Fin" }) {
            m.selected = fin.id; await wait(1)
            let top = m.mail(for: fin.id).first { !$0.message.done }!
            await click(w, self.at(w, 1080, 360))
            check("opening mail marks it read", m.letters.first { $0.id == top.id }?.message.seen == true)
            m.move(m.letters.first { $0.id == top.id }!, to: m.manager); await wait()
            check("moved mail is with manager", m.mail(for: m.manager.id).contains { $0.id == top.id })
            await key(w, "z", 6, .command); await wait()
            check("command-Z undoes the move", m.mail(for: fin.id).contains { $0.id == top.id })
            m.remove(fin); await wait()
            check("removed person's mail kept", m.mail(for: m.manager.id).contains { $0.id == top.id })
            check("room dropped their desk", scene.spot(fin.id) == nil)
        }
        // Jev, simulated: settings, connection, failure and recovery through the real window.
        m.selected = nil; await wait(0.8)
        await key(w, ",", 43, .command); await wait(0.9)
        if let s = w.attachedSheet {
            // Settings opens on General. Sorting is the third tab, measured from the settings render.
            await click(s, self.at(s, 324, 72)); await wait(0.5)
            if let f = find(NSTextField.self, in: s.contentView) { await click(s, f.convert(CGPoint(x: f.bounds.midX, y: f.bounds.midY), to: nil)) }
            for ch in "simulated" { await key(s, String(ch)) }
            await key(s, "\r", 36); await wait(0.8)
            check("typing a key connects Jev", m.usesJev)
            check("key is kept in the secret store", (try? m.secrets.read("typesafe")) == "simulated")
            await click(s, self.at(s, 516, 588)); await wait(0.8)
            check("settings closed", w.attachedSheet == nil)
        } else { check("settings opens with command-comma", false) }
        await m.deliverDemo(); await wait()
        check("new mail is sorted by Jev", m.letters.contains { $0.assignment.judgment?.model == "jev-1.14.0" } && m.tokens > 0)
        FakeJev.status = 401; await m.deliverDemo(); await wait()
        check("rejected key keeps mail waiting", m.waiting == 1 && m.sortIssue?.badKey == true && m.problem == nil)
        FakeJev.status = 200; await m.sortWaiting(); await wait()
        check("sorting resumes with nothing lost", m.waiting == 0 && m.sortIssue == nil)
        let again = try? OfficeModel(store: Store(path: path))
        check("everything persisted", again?.people == m.people && again?.letters == m.letters)
        // Gmail, simulated: connect, held backlog, new mail, expiry, disconnect.
        let demoLetters = m.letters, jevCalls = FakeJev.calls
        // One click on Connect Gmail in the demo's top bar, and the simulated browser approves.
        // Measured from the top bar render: it sits just left of the tool group (Deliver demo mail, People, New person, Settings).
        await click(w, self.at(w, 1030, 40))
        for _ in 0..<40 where app.office !== real { await wait(0.1) }
        await wait(1.5)
        check("Connect Gmail button signs in with one click", app.signInError == nil && app.office === real && real.workers.map(\.name) == m.workers.map(\.name))
        let realScene = find(SKView.self, in: w.contentView)?.scene as? OfficeScene
        check("window shows the real office", realScene != nil && realScene !== scene && real.workers.allSatisfy { realScene?.spot($0.id) != nil })
        check("older mail is held and nothing was sent", real.held == 14 && real.letters.isEmpty && FakeJev.calls == jevCalls)
        FakeGoogle.extra = ["b3"]; await app.gmail.sync(); await wait(0.6)
        check("new mail is sorted straight away", real.letters.map(\.id) == ["b3"] && real.held == 14)
        FakeGoogle.expired = true; await app.gmail.sync(); await wait()
        check("expired sign-in is reported", app.gmail.phase == .failed(.signedOut) && real.letters.count == 1)
        FakeGoogle.expired = false
        _ = await app.connect(FakeGoogle.client); await wait(1)
        check("signing in again recovers", app.gmail.phase == .idle && real.held == 14)
        await click(w, self.at(w, 86, backlogY(w))); await wait(1)
        check("clicking Sort them sorts the older mail", real.held == 0 && real.letters.count == 15)
        check("demo mail stayed separate", m.letters == demoLetters)
        app.show(m); await wait(0.8); check("demo office can be visited", app.office === m); app.show(real); await wait(0.8)
        await app.disconnect(erase: true); await wait(1)
        check("erase returns to the demo and empties real mail", app.office === m && real.letters.isEmpty && real.workers.count == m.workers.count && (try? sharedKeys.read("google")) == nil as String?)
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: realPath + suffix) }
        check("no errors shown", m.problem == nil)
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
        print("outside input blocked:", w.outside.count, Dictionary(grouping: w.outside, by: { $0 }).mapValues(\.count), "app active:", NSApp.isActive)
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        return failures == 0
    }
}
