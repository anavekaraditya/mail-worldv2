import AppKit
import ImageIO
import SwiftUI
import SpriteKit
import MailroomCore

/// Renders offscreen: `Mailroom --snapshot <folder>`. Needs no screen-recording permission.
enum Snapshot {
    @MainActor static func run(_ folder: String) async {
        let dir = URL(fileURLWithPath: folder)
        func save(_ i: CGImage, _ n: String) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(n)) }
        func room(_ n: String, _ size: CGSize, _ desks: [DeskState], calm: Bool = false, zoom: CGFloat = 1) {
            let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = OfficeScene(size: size)
            scene.calm = calm; scene.apply(desks); scene.start(); scene.zoom(zoom); view.presentScene(scene)
            if let i = view.texture(from: scene)?.cgImage() { save(i, n) }
            else { print("no image for \(n)") }
        }
        /// The room with time running, so idle animations (clock, sleepers, steam, dust) can be watched as a GIF.
        func life(_ n: String, _ size: CGSize, _ desks: [DeskState], frames: Int = 48, every: Double = 0.125) async {
            let win = NSWindow(contentRect: CGRect(origin: CGPoint(x: -6000, y: -6000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = OfficeScene(size: size)
            win.contentView = view; win.orderFrontRegardless()
            scene.apply(desks); view.presentScene(scene); scene.zoom(0.75)
            try? await Task.sleep(for: .seconds(1.5))
            guard let gif = CGImageDestinationCreateWithURL(dir.appendingPathComponent(n) as CFURL, "com.compuserve.gif" as CFString, frames, nil) else { return }
            CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for _ in 0..<frames {
                if let i = view.texture(from: scene)?.cgImage() {
                    CGImageDestinationAddImage(gif, i, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: every]] as CFDictionary)
                }
                try? await Task.sleep(for: .seconds(every))
            }
            CGImageDestinationFinalize(gif); win.orderOut(nil)
        }
        /// A live drawer whose list is scrolled down, to show what scrolling does to it.
        func scrolled<V: View>(_ n: String, _ size: CGSize, _ v: V) async {
            let host = NSHostingView(rootView: v.frame(width: size.width, height: size.height).background(Color(0x7A0A1B)))
            let win = NSWindow(contentRect: CGRect(origin: CGPoint(x: -6000, y: -6000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            win.contentView = host; host.frame = CGRect(origin: .zero, size: size); win.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(400))
            func scrollers(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrollers) }
            let lists = scrollers(host).filter { s in s.hasVerticalScroller || s.documentView.map({ $0.frame.height > s.contentSize.height }) == true }
            func scroll() { for s in lists { s.contentView.scroll(to: CGPoint(x: 0, y: 160)); s.reflectScrolledClipView(s.contentView) } }
            scroll()
            // The fold makes the list taller, which nudges its offset by a varying fraction of a pixel. Settle, then pin it again so every run matches.
            try? await Task.sleep(for: .milliseconds(800))
            scroll()
            try? await Task.sleep(for: .milliseconds(300))
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep); if let i = rep.cgImage { save(i, n) } }
            win.orderOut(nil)
        }
        func panel<V: View>(_ n: String, _ size: CGSize, _ v: V) async {
            let host = NSHostingView(rootView: v.frame(width: size.width, height: size.height).background(Color(0x7A0A1B)))
            let win = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            win.contentView = host; host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(250))
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep); if let i = rep.cgImage { save(i, n) } }
        }
        /// The opening over the room, with the room framed as the app frames it at that point of the step in.
        func opening(_ size: CGSize, _ desks: [DeskState], t: Double, x: Double) async -> CGImage? {
            let view = SKView(frame: CGRect(origin: .zero, size: size)), scene = OfficeScene(size: size)
            scene.apply(desks); scene.start(); scene.arrival(CGFloat(x)); view.presentScene(scene)
            guard let room = view.texture(from: scene)?.cgImage() else { return nil }
            let host = NSHostingView(rootView: ZStack {
                Image(decorative: room, scale: CGFloat(room.width) / size.width).resizable()
                Splash.Frame(t: t, x: x)
            }.frame(width: size.width, height: size.height))
            let win = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            win.contentView = host; host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(120))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
            host.cacheDisplay(in: host.bounds, to: rep); return rep.cgImage
        }
        PersonEditor.fixedSeed = 7  // New people get a random look. Renders must repeat exactly.
        do {
            let m = try OfficeModel(store: Store())
            await m.seedDemo()
            room("room.png", CGSize(width: 1280, height: 800), m.desks)
            room("wide.png", CGSize(width: 1280, height: 800), m.desks, zoom: 1.6)
            await life("room-life.gif", CGSize(width: 960, height: 600), m.desks)
            let o = CGSize(width: 1280, height: 800)
            for (n, t, x) in [("opening-door", 0.5, 0.0), ("opening-name", 1.0, 0.0), ("opening-step-30", 1.0, 0.3), ("opening-step-60", 1.0, 0.6), ("opening-step-85", 1.0, 0.85)] {
                if let i = await opening(o, m.desks, t: t, x: x) { save(i, n + ".png") }
            }
            // The whole opening at 30 frames a second, to watch the handoff.
            if let gif = CGImageDestinationCreateWithURL(dir.appendingPathComponent("opening.gif") as CFURL, "com.compuserve.gif" as CFString, 0, nil) {
                CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
                let c = Splash.Clock(), fps = 30.0, half = CGSize(width: 640, height: 400)
                for f in 0..<Int((c.leaves + c.leave + 0.4) * fps) {
                    let e = Double(f) / fps
                    if let i = await opening(half, m.desks, t: c.t(e), x: c.x(e, leftAt: c.leaves)) {
                        CGImageDestinationAddImage(gif, i, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary)
                    }
                }
                CGImageDestinationFinalize(gif)
            }
            // People standing in the doorway light with nothing new must not look lit.
            let quiet = m.desks.map { d in d.person.name == "Mara" || d.person.name == "June" ? DeskState(person: d.person, open: d.open) : d }
            room("spotlight.png", CGSize(width: 1280, height: 800), quiet)
            let fin = m.workers.first { $0.name == "Fin" }!
            await panel("bar.png", CGSize(width: 960, height: 90), TopBar(model: m, add: {}, showPeople: .constant(false)).padding(14))
            await panel("welcome.png", CGSize(width: 460, height: 240), WelcomeCard(model: m, add: {}, close: {}).padding(20))
            await panel("people-list.png", CGSize(width: 320, height: 380), PeopleList(model: m, add: {}, close: {}))
            let d = CGSize(width: 440, height: 720)
            await panel("drawer-fin.png", d, MailDrawer(model: m, person: fin, opened: .constant(m.mail(for: fin.id).first?.id), scrolls: false) { _ in }.padding(14))
            if let l = m.mail(for: fin.id).first { await panel("reader.png", CGSize(width: 680, height: 600), MailReader(model: m, person: fin, letter: l) {}.padding(24)) }
            await panel("drawer-mara.png", d, MailDrawer(model: m, person: m.manager, scrolls: false) { _ in }.padding(14))
            m.setSummaries("test", FakeSummarizer()); await m.summarize(m.manager)
            await panel("drawer-brief.png", CGSize(width: 440, height: 1100), MailDrawer(model: m, person: m.manager, scrolls: false) { _ in }.padding(14))
            await panel("drawer-brief-folded.png", d, MailDrawer(model: m, person: m.manager, scrolls: false, briefOpen: false) { _ in }.padding(14))
            await scrolled("drawer-brief-scrolled.png", d, MailDrawer(model: m, person: m.manager) { _ in }.padding(14))
            await panel("summary-settings.png", CGSize(width: 560, height: 320), SummarySettings(model: m, app: nil).padding(24).background(Color.panel).foregroundStyle(Color.paper))
            m.setSummaries("claude", nil)
            await panel("summary-claude.png", CGSize(width: 560, height: 420), SummarySettings(model: m, app: nil).padding(24).background(Color.panel).foregroundStyle(Color.paper))
            m.setSummaries("off", nil)
            let some = Set(m.mail(for: m.manager.id).prefix(3).map(\.id))
            await panel("drawer-select.png", CGSize(width: 440, height: 1180), MailDrawer(model: m, person: m.manager, scrolls: false, picked: some) { _ in }.padding(14))
            await panel("drawer-reply.png", d, MailDrawer(model: m, person: m.manager, scrolls: false, filter: .new) { _ in }.padding(14))
            let e = CGSize(width: 820, height: 620)
            await panel("editor-new.png", e, PersonEditor(model: m, person: nil))
            await panel("editor-custom.png", e, PersonEditor(model: m, person: Person(name: "Nina", category: "School", details: "Anything from my kid's school or teachers", look: fin.look)))
            await panel("editor-look.png", e, PersonEditor(model: m, person: fin, tab: 1))
            let otto = Person(name: "Otto", category: "Travel", details: "Flights", look: PersonEditor.randomLook()); m.save(otto)
            await panel("drawer-empty.png", d, MailDrawer(model: m, person: m.person(otto.id)!, scrolls: false) { _ in }.padding(14))
            await panel("notice.png", CGSize(width: 620, height: 80), NoticeBar(model: m, notice: m.notice!))
            let j = try OfficeModel(store: Store(), makeClient: FakeJev.client)
            await j.seedDemo()
            let sz = CGSize(width: 560, height: 620)
            await panel("settings-off.png", sz, SettingsView(model: j, tab: .sorting))
            await panel("settings-general.png", sz, SettingsView(model: j))
            await panel("settings-bad.png", sz, SettingsView(model: j, startWithError: JevError.badKey.message))
            let tryOtto = Person(name: "Otto", category: "Travel", details: Preset.all[6].details, look: fin.look)
            let result = await j.trial(tryOtto, limit: 8)
            await panel("editor-try.png", CGSize(width: 820, height: 1120), PersonEditor(model: j, person: tryOtto, trial: result, height: 1120))
            _ = await j.connectJev("simulated"); await j.resortUnsorted(all: true)
            await panel("settings-on.png", sz, SettingsView(model: j, tab: .sorting))
            await panel("bar-jev.png", CGSize(width: 960, height: 90), TopBar(model: j, add: {}, showPeople: .constant(false)).padding(14))
            FakeJev.status = 529; await j.deliverDemo()
            await panel("issue-busy.png", CGSize(width: 700, height: 90), IssueBar(model: j, issue: j.sortIssue!) {}.padding(14))
            FakeJev.status = 401; await j.sortWaiting()
            await panel("issue-key.png", CGSize(width: 700, height: 90), IssueBar(model: j, issue: j.sortIssue!) {}.padding(14))
            FakeJev.status = 200
            let keys = MemorySecrets(); FakeGoogle.expired = false
            let real = try OfficeModel(store: Store(), isDemo: false, secrets: keys, makeClient: FakeJev.client)
            let app = AppSession(demo: j, gmail: GmailSync(model: real, secrets: keys, session: FakeGoogle.session)); app.openURL = FakeGoogle.approve; app.builtIn = FakeGoogle.client
            await panel("bar-connect.png", CGSize(width: 960, height: 90), TopBar(model: j, add: {}, showPeople: .constant(false), app: app).padding(14))
            await panel("gmail-oneclick.png", CGSize(width: 560, height: 300), GmailSettings(app: app).padding(24).background(Color.panel).foregroundStyle(Color.paper))
            app.builtIn = nil
            await panel("gmail-off.png", CGSize(width: 560, height: 760), GmailSettings(app: app, startWith: .badFile, steps: true).padding(24).background(Color.panel).foregroundStyle(Color.paper))
            await panel("settings-gmail-off.png", sz, SettingsView(model: j, app: app, tab: .gmail))
            app.builtIn = FakeGoogle.client
            if let e = await app.connect(FakeGoogle.client) { print("connect", e) }
            await app.gmail.sync()
            await panel("settings-gmail-on.png", sz, SettingsView(model: real, app: app, tab: .gmail))
            await panel("settings-summaries.png", sz, SettingsView(model: real, app: app, tab: .summaries))
            await panel("backlog.png", CGSize(width: 560, height: 140), BacklogBar(model: real, gmail: app.gmail) {}.padding(14))
            _ = await real.connectJev("simulated")
            await panel("backlog-jev.png", CGSize(width: 560, height: 140), BacklogBar(model: real, gmail: app.gmail) {}.padding(14))
            await real.sortHeld()
            if let p = real.people.first(where: { !real.mail(for: $0.id).isEmpty }) { await panel("drawer-real.png", d, MailDrawer(model: real, person: p, opened: .constant(real.mail(for: p.id).first?.id), scrolls: false) { _ in }.padding(14)) }
            FakeGoogle.expired = true; await app.gmail.sync()
            await panel("gmail-expired.png", CGSize(width: 560, height: 320), GmailSettings(app: app).padding(24).background(Color.panel).foregroundStyle(Color.paper))
            await panel("gmail-bar.png", CGSize(width: 700, height: 90), GmailBar(gmail: app.gmail) {}.padding(14))
        } catch { print("snapshot failed: \(error)") }
        for t in [0.0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.85, 1.0] { save(Logo.image(512, t: t), "logo-\(Int(t * 100)).png") }
        // The opening as a GIF, to watch without launching the app.
        if let gif = CGImageDestinationCreateWithURL(dir.appendingPathComponent("opening.gif") as CFURL, "com.compuserve.gif" as CFString, 70, nil) {
            CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for i in 0..<70 {
                let hold = i >= 57
                CGImageDestinationAddImage(gif, Logo.image(320, t: min(1, Double(i) / 56)), [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: hold && i == 69 ? 1.2 : 1.9 / 56]] as CFDictionary)
            }
            CGImageDestinationFinalize(gif)
        }
        save(Logo.image(1024), "icon.png"); save(Logo.image(64), "icon-64.png"); save(Logo.image(32), "icon-32.png")
        let looks = Look.Hair.allCases.enumerated().map { i, h in Look(skin: [0xF3CFB0, 0xD79A72, 0x8A5536][i % 3], hair: h, hairColor: [0x2A1A1E, 0x7A2E1E, 0xC98A3A][i % 3], outfit: Look.Outfit.allCases[i % 4], accent: [0x4FA39A, 0xE2A23B, 0x7C6BB0, 0xD9795D][i % 4], accessory: Look.Accessory.allCases[i % 4]) }
        let cell = PersonRenderer.size
        save(ArtKit.image(CGSize(width: cell.width * 7, height: cell.height * CGFloat(looks.count)), anchor: .zero, scale: 1.2) { pen in
            pen.g.setFillColor(cg(0x7A0A1B)); pen.g.fill(CGRect(x: 0, y: 0, width: 4000, height: 4000))
            for (y, l) in looks.enumerated() { for (x, p) in Pose.allCases.enumerated() {
                pen.g.saveGState(); pen.g.translateBy(x: CGFloat(x) * cell.width + PersonRenderer.anchor.x, y: CGFloat(y) * cell.height + PersonRenderer.anchor.y)
                PersonRenderer.draw(pen, l, p); pen.g.restoreGState()
            } }
        }, "people.png")
    }
}
