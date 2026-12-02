import SwiftUI
import MailroomCore

struct MailDrawer: View {
    @ObservedObject var model: OfficeModel
    let person: Person
    var edit: (Person) -> Void
    var scrolls = true
    /// The email shown in the reader popup. Owned by the office so the popup can sit in the middle of the room.
    @Binding var opened: String?
    @State private var showDone = false
    @State private var filter = Filter.all
    @State private var query = ""
    @State private var picking = false
    @State private var picked: Set<String> = []
    @FocusState private var searching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The brief folds away once the list scrolls, to give the mail room. Opening it again resets where that counts from.
    @State private var briefOpen = true
    @State private var openedAt: CGFloat = 0
    @State private var scrollTop: CGFloat = 0

    enum Filter: String, CaseIterable { case all = "All", new = "New", reply = "Needs reply", urgent = "Urgent" }
    private func keep(_ l: Letter) -> Bool { keep(l, filter) }
    private func keep(_ l: Letter, _ f: Filter) -> Bool {
        let j = l.assignment.judgment
        switch f {
        case .all: break
        case .new: if l.message.seen { return false }
        case .reply: if (j?.needsReply ?? 0) < 0.6 { return false }
        case .urgent: if (j?.urgency ?? 0) < 2.5 { return false }
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || [l.message.from, l.message.subject, l.message.snippet].contains { $0.localizedCaseInsensitiveContains(q) }
    }

    init(model: OfficeModel, person: Person, opened: Binding<String?> = .constant(nil), scrolls: Bool = true, picked: Set<String>? = nil, filter: Filter = .all, briefOpen: Bool = true, edit: @escaping (Person) -> Void) {
        self.model = model; self.person = person; self.edit = edit; self.scrolls = scrolls
        _opened = opened; _filter = State(initialValue: filter); _briefOpen = State(initialValue: briefOpen)
        if let picked { _picking = State(initialValue: true); _picked = State(initialValue: picked) }
    }

    var body: some View {
        let mail = model.mail(for: person.id), allOpen = mail.filter { !$0.message.done }
        let open = allOpen.filter(keep), done = mail.filter { $0.message.done && keep($0) }
        VStack(spacing: 0) {
            header(allOpen)
            if !mail.isEmpty { tools(allOpen) }
            Rectangle().fill(Color.ink).frame(height: 2)
            if !allOpen.isEmpty && filter == .all && query.isEmpty && !picking, model.summarizer != nil {
                BriefCard(model: model, person: person, expanded: Binding(get: { briefOpen }, set: { setBrief($0) })) { id in opened = id; filter = .all }
                    .padding(.horizontal, 12).padding(.top, 12)
            }
            if mail.isEmpty { empty("Nothing here yet", person.isManager ? "Mail with no clear desk lands here." : "New \(person.category.lowercased()) mail will arrive at this desk.") }
            else if open.isEmpty && done.isEmpty { empty("Nothing matches", "Try another filter or search.") }
            else if scrolls {
                ScrollViewReader { reader in
                    ScrollView {
                        list(open, done).background(ScrollWatcher { y in
                            scrollTop = y
                            // Only a real scroll down folds it, not the small bounce at the top.
                            if briefOpen && y > openedAt + 30 { setBrief(false) }
                        })
                    }
                    .onChange(of: opened) { if let id = opened { withAnimation(.easeOut(duration: 0.15)) { reader.scrollTo(id) } } }
                }
            } else { list(open, done); Spacer(minLength: 0) }
            if picking { bulk(open) }
        }
        .frame(width: 400).frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14)).inked(14).foregroundStyle(Color.paper)
        .accessibilityElement(children: .contain).accessibilityLabel("\(person.name)'s mail")
        .onReceive(MacBridge.shared.commands) { run($0, open) }
    }

    private func setBrief(_ open: Bool) {
        guard open != briefOpen else { return }
        if open { openedAt = max(0, scrollTop) }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { briefOpen = open }
    }

    /// Keyboard commands from the Go menu, acting on the emails as they are listed.
    private func run(_ c: DrawerCommand, _ shown: [Letter]) {
        if c == .search { searching = true; return }
        guard !picking, !shown.isEmpty else { return }
        let i = shown.firstIndex { $0.id == opened }
        func go(_ l: Letter) { opened = l.id; if !l.message.seen { model.markSeen([l.id]) } }
        switch c {
        case .nextMail: go(shown[i.map { min($0 + 1, shown.count - 1) } ?? 0])
        case .previousMail: go(shown[i.map { max($0 - 1, 0) } ?? 0])
        case .markDone:
            guard let i else { return }
            let next = shown.indices.contains(i + 1) ? shown[i + 1] : i > 0 ? shown[i - 1] : nil
            model.setDone(shown[i], true)
            if let next { go(next) } else { opened = nil }
        case .search: break
        }
    }

    private func header(_ open: [Letter]) -> some View {
        let fresh = open.filter { !$0.message.seen }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Portrait(look: person.look, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.title(18)).lineLimit(1)
                    Text(person.isManager ? "Manager" : person.category).font(.system(size: 13)).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer()
                Button { edit(person) } label: { Image(systemName: "pencil") }.buttonStyle(IconButton()).help("Edit \(person.name)").accessibilityLabel("Edit \(person.name)")
                Button { model.selected = nil } label: { Image(systemName: "xmark") }.buttonStyle(IconButton()).help("Close").accessibilityLabel("Close")
            }
            HStack {
                Text(open.isEmpty ? "All clear" : fresh.isEmpty ? "\(open.count) open" : "\(open.count) open, \(fresh.count) new").font(.system(size: 13)).foregroundStyle(Color.soft)
                Spacer()
                if !fresh.isEmpty { Button("Mark all read") { model.markSeen(fresh.map(\.id)) }.buttonStyle(PaperButton()) }
                if person.isManager && !model.workers.isEmpty && !model.unsorted.isEmpty {
                    Button("Check again") { Task { await model.resortUnsorted() } }.buttonStyle(PaperButton()).disabled(model.sorting)
                }
            }.frame(minHeight: 32)
        }.padding(16).padding(.top, 10)
        // Their accent color, the same as the mug on their desk.
        .overlay(alignment: .top) { Rectangle().fill(Color(person.look.accent)).frame(height: 12).overlay(alignment: .bottom) { Rectangle().fill(Color.ink).frame(height: 2) } }
    }

    /// Filters and search. Counts come from all open mail at this desk.
    private func tools(_ open: [Letter]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.soft).accessibilityHidden(true)
                TextField("Search", text: $query, prompt: Text("Search \(person.name)'s mail").foregroundStyle(Color.soft.opacity(0.8))).textFieldStyle(.plain).font(.system(size: 13)).focused($searching)
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(Color.soft).accessibilityLabel("Clear search") }
            }.padding(.horizontal, 10).frame(height: 32).well(8)
                Button(picking ? "Cancel" : "Select") { picking.toggle(); picked = []; opened = nil }.buttonStyle(PaperButton(prominent: picking))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Filter.allCases, id: \.self) { f in
                        let n = f == .all ? open.count : open.filter { keep($0, f) }.count
                        // An empty filter is noise. The chosen one stays so the user can see and leave it.
                        if f == .all || n > 0 || filter == f { Button { filter = f } label: { Text(f == .all ? "All \(n)" : "\(f.rawValue) \(n)") }
                            .buttonStyle(Chip(on: filter == f)).accessibilityAddTraits(filter == f ? .isSelected : []) }
                    }
                }.padding(.vertical, 2)
            }
        }.padding(.horizontal, 16).padding(.bottom, 12)
    }

    /// Acts on the emails ticked while selecting.
    private func bulk(_ shown: [Letter]) -> some View {
        let chosen = model.mail(for: person.id).filter { picked.contains($0.id) }
        return VStack(spacing: 10) {
            HStack {
                Text(chosen.isEmpty ? "Tick emails to act on them" : "\(chosen.count) selected").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(picked.count == shown.count && !shown.isEmpty ? "Select none" : "Select all \(shown.count)") {
                    picked = picked.count == shown.count ? [] : Set(shown.map(\.id))
                }.buttonStyle(PaperButton())
            }
            HStack(spacing: 8) {
                Button("Mark done") { model.setDone(chosen, true); picked = []; picking = false }.buttonStyle(PaperButton(prominent: true))
                Button("Mark read") { model.markSeen(chosen.map(\.id)); picked = [] }.buttonStyle(PaperButton())
                Menu {
                    ForEach(model.people.filter { $0.id != person.id }) { p in Button("\(p.name), \(p.isManager ? "Manager" : p.category)") { model.move(chosen, to: p); picked = []; picking = false } }
                } label: { Label("Move to", systemImage: "chevron.down") }.menuStyle(.button).buttonStyle(PaperButton()).fixedSize()
                Spacer()
            }.disabled(chosen.isEmpty)
        }
        .padding(16).background(Color(0x2A0710)).overlay(alignment: .top) { Rectangle().fill(Color.ink).frame(height: 2) }
    }

    private func empty(_ a: String, _ b: String) -> some View {
        VStack(spacing: 6) {
            Image(nsImage: PersonRenderer.image(person.look, .dozing)).resizable().scaledToFit().frame(height: 150).accessibilityHidden(true)
            Text(a).font(.system(size: 15, weight: .semibold)); Text(b).font(.system(size: 13)).foregroundStyle(Color.soft).multilineTextAlignment(.center)
        }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func list(_ open: [Letter], _ done: [Letter]) -> some View {
        LazyVStack(spacing: 0) {
            if open.isEmpty { Text("Everything here is done.").font(.system(size: 13)).foregroundStyle(Color.soft).padding(24) }
            ForEach(Self.days(open), id: \.0) { day, ls in
                Text(day.uppercased()).font(.system(size: 11, weight: .heavy, design: .rounded)).kerning(0.8).foregroundStyle(Color.soft)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(ls) { row($0) }
            }
            if !done.isEmpty {
                Button { showDone.toggle() } label: {
                    HStack { Text("Done (\(done.count))").font(.system(size: 13, weight: .semibold)); Spacer(); Image(systemName: showDone ? "chevron.up" : "chevron.down") }
                        .padding(16).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color.soft)
                if showDone { ForEach(done) { row($0) } }
            }
        }
    }

    /// Today, Yesterday, then weekday names for this week, then month and year.
    static func days(_ ls: [Letter], now: Date = Date()) -> [(String, [Letter])] {
        let cal = Calendar.current
        func name(_ d: Date) -> String {
            if cal.isDateInToday(d) { return "Today" }
            if cal.isDateInYesterday(d) { return "Yesterday" }
            if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day, days < 7 { return d.formatted(.dateTime.weekday(.wide)) }
            return d.formatted(.dateTime.month(.wide).year())
        }
        var out: [(String, [Letter])] = []
        for l in ls { let n = name(l.message.date); if out.last?.0 == n { out[out.count - 1].1.append(l) } else { out.append((n, [l])) } }
        return out
    }

    private func row(_ l: Letter) -> some View {
        let isOpen = opened == l.id, fresh = !l.message.seen
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if picking { if picked.contains(l.id) { picked.remove(l.id) } else { picked.insert(l.id) }; return }
                opened = l.id
                if fresh { model.markSeen([l.id]) }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    if picking { Image(systemName: picked.contains(l.id) ? "checkmark.square.fill" : "square").font(.system(size: 15, weight: .bold)).foregroundStyle(picked.contains(l.id) ? Color.newMail : .soft).frame(width: 10).padding(.top, 1) } else {
                    Circle().fill(fresh ? Color.newMail : .clear).overlay(Circle().strokeBorder(fresh ? Color.ink : .clear, lineWidth: 1.5)).frame(width: 10, height: 10).padding(.top, 4) }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sender(l)).font(.system(size: 13, weight: fresh ? .bold : .regular)).lineLimit(1)
                            Spacer()
                            Text(l.message.date, format: .relative(presentation: .named)).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize()
                        }
                        Text(l.message.subject.isEmpty ? "(no subject)" : l.message.subject).font(.system(size: 14, weight: fresh ? .bold : .medium)).lineLimit(1)
                        if let line = model.lines[l.id] {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Image(systemName: "text.line.first.and.arrowtriangle.forward").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.newMail).accessibilityHidden(true)
                                Text(line).font(.system(size: 13)).foregroundStyle(Color.paper.opacity(0.92)).lineLimit(3)
                            }.accessibilityLabel("Summary: \(line)")
                        } else { Text(l.message.snippet).font(.system(size: 13)).foregroundStyle(Color.soft).lineLimit(2) }
                        flags(l)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint(picking ? "Select" : "Open").accessibilityAddTraits(picking && picked.contains(l.id) ? .isSelected : []).accessibilityValue(fresh ? "Unread" : "Read")
            if !picking, let s = model.suggestion(l) { suggest(l, s).padding(.leading, 34).padding(.bottom, 12) }
            Rectangle().fill(Color.ink.opacity(0.6)).frame(height: 1.5).padding(.leading, 34)
        }.background(isOpen && !picking ? Color.well : .clear)
        .overlay(alignment: .leading) { if isOpen && !picking { Rectangle().fill(Color.newMail).frame(width: 4) } }
        .id(l.id)
    }

    private func sender(_ l: Letter) -> String { Self.sender(l) }
    static func sender(_ l: Letter) -> String {
        let name = l.message.from.split(separator: "<").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return name.isEmpty ? l.message.from : name
    }
    @ViewBuilder private func flags(_ l: Letter) -> some View {
        let j = l.assignment.judgment, urgent = (j?.urgency ?? 0) >= 2.5, reply = (j?.needsReply ?? 0) >= 0.6
        if urgent || reply {
            HStack(spacing: 12) {
                if urgent { Label("Urgent", systemImage: "light.beacon.max.fill").foregroundStyle(Color.danger) }
                if reply { Label("Needs a reply", systemImage: "arrowshape.turn.up.left.fill").foregroundStyle(Color.paper) }
            }.font(.system(size: 12, weight: .semibold)).padding(.top, 2)
        }
    }
    private func suggest(_ l: Letter, _ p: Person) -> some View {
        Button { model.move(l, to: p) } label: { Label("Give to \(p.name)", systemImage: "arrow.right") }.buttonStyle(PaperButton())
    }
}

/// What matters at this desk, written by the summariser. Every point links to the emails it came from.
struct BriefCard: View {
    @ObservedObject var model: OfficeModel
    let person: Person
    @Binding var expanded: Bool
    var open: (String) -> Void

    init(model: OfficeModel, person: Person, expanded: Binding<Bool> = .constant(true), open: @escaping (String) -> Void) {
        self.model = model; self.person = person; _expanded = expanded; self.open = open
    }

    var body: some View {
        let basis = OfficeModel.basis(model.briefMail(person.id)), brief = model.briefs[person.id], current = brief?.basis == basis
        VStack(alignment: .leading, spacing: expanded ? 10 : 6) {
            HStack(spacing: 6) {
                Button { expanded.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles").foregroundStyle(Color.newMail).accessibilityHidden(true)
                        Text("WHAT MATTERS").font(.system(size: 11, weight: .heavy, design: .rounded)).kerning(0.8)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.soft)
                            .rotationEffect(.degrees(expanded ? 0 : -90)).accessibilityHidden(true)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(expanded ? "Hide the brief" : "Show the brief")
                .accessibilityLabel("What matters").accessibilityValue(expanded ? "Shown" : "Hidden")
                .accessibilityHint(expanded ? "Hides the brief" : "Shows the brief")
                if let r = model.reading[person.id] {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text(r.of == 0 ? "Writing…" : "Reading \(r.done) of \(r.of)…").font(.system(size: 12)).foregroundStyle(Color.soft)
                } else if brief != nil {
                    Button { Task { await model.summarize(person, force: true) } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.plain).foregroundStyle(Color.soft).help("Write again").accessibilityLabel("Write the brief again")
                }
            }
            if !expanded {
                // Folded: just enough to know whether it is worth opening.
                if let first = brief?.points.first, model.summaryIssue[person.id] == nil {
                    let more = (brief?.points.count ?? 1) - 1
                    Text(first.text + (more > 0 ? "  +\(more) more" : "")).font(.system(size: 12)).foregroundStyle(Color.soft).lineLimit(1)
                }
            } else if let e = model.summaryIssue[person.id] {
                Label(e.message, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger).fixedSize(horizontal: false, vertical: true)
                Button("Try again") { Task { await model.summarize(person, force: true) } }.buttonStyle(PaperButton())
            } else if let brief {
                ForEach(Array(brief.points.enumerated()), id: \.offset) { _, p in point(p) }
                Text("\(current ? "" : "Older brief. ")\(model.summarizer is ClaudeSummarizer ? "Written by Claude" : "Written on this Mac"). Summaries can miss things, so open an email for the details.")
                    .font(.system(size: 11)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            } else if model.reading[person.id] == nil {
                Text("Nothing summarised yet.").font(.system(size: 13)).foregroundStyle(Color.soft)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).well(10)
        .accessibilityElement(children: .contain).accessibilityLabel("What matters at \(person.name)'s desk")
        .task(id: basis) { await model.summarize(person) }
    }

    private func point(_ p: Brief.Point) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(Color.newMail).frame(width: 6, height: 6).offset(y: -2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(p.text).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    ForEach(p.sources.prefix(3), id: \.self) { id in
                        if let l = model.letters.first(where: { $0.id == id }) {
                            Button { open(id) } label: { Text(source(l)).lineLimit(1) }.buttonStyle(Chip(on: false)).help(l.message.subject)
                                .accessibilityLabel("Open \(l.message.subject)")
                        }
                    }
                    if p.sources.count > 3 { Text("+\(p.sources.count - 3)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.soft) }
                }
            }
        }
    }
    private func source(_ l: Letter) -> String {
        let n = l.message.from.split(separator: "<").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return String((n.isEmpty ? l.message.from : n).prefix(18))
    }
}

/// Reports how far the enclosing scroll view has moved down from its top. Watches AppKit directly,
/// because a GeometryReader inside a SwiftUI ScrollView does not hear about every scroll on macOS 14.
private struct ScrollWatcher: NSViewRepresentable {
    var changed: (CGFloat) -> Void
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ v: Probe, context: Context) { v.changed = changed }

    final class Probe: NSView {
        var changed: ((CGFloat) -> Void)?
        private var watching: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let w = watching { NotificationCenter.default.removeObserver(w); watching = nil }
            guard window != nil, let clip = enclosingScrollView?.contentView else { return }
            clip.postsBoundsChangedNotifications = true
            watching = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self, weak clip] _ in
                guard let clip else { return }
                let y = clip.isFlipped ? clip.bounds.minY : (clip.documentView.map { $0.frame.height - clip.bounds.maxY } ?? 0)
                self?.changed?(y)
            }
        }
        deinit { if let w = watching { NotificationCenter.default.removeObserver(w) } }
    }
}
