import SwiftUI
import MailroomCore

struct PersonEditor: View {
    @ObservedObject var model: OfficeModel
    @State var draft: Person
    @State private var custom: Bool
    @State private var tried = false
    @State private var confirmRemove = false
    @State private var trial: Result<[OfficeModel.Trial], JevError>?
    @State private var trying: Task<Void, Never>?
    @State private var tab: Int
    @Environment(\.dismiss) private var dismiss
    private let isNew: Bool
    private let height: CGFloat

    static let skins: [UInt32] = [0xF6DAC0, 0xF0C6A2, 0xE0A97E, 0xC98A64, 0x8A5536, 0x5E3826]
    static let hairs: [UInt32] = [0x22141A, 0x4A2A20, 0x7A2E1E, 0xC98A3A, 0xE6CFA0, 0x9A8E92, 0x7C4A8E, 0x2F7F86]
    static let accents: [UInt32] = [0xEFE9E4, 0xE2A23B, 0xD9795D, 0xC95C80, 0x7C6BB0, 0x4F79A8, 0x4FA39A, 0x6FA05A]

    /// Set by screenshot renders so a new person always gets the same look.
    nonisolated(unsafe) static var fixedSeed: UInt64?

    static func randomLook() -> Look {
        var g = AnyRandom(fixedSeed)
        return Look(skin: skins.randomElement(using: &g)!, hair: Look.Hair.allCases.randomElement(using: &g)!, hairColor: hairs.randomElement(using: &g)!,
                    outfit: Look.Outfit.allCases.randomElement(using: &g)!, accent: accents.randomElement(using: &g)!, accessory: Look.Accessory.allCases.randomElement(using: &g)!)
    }

    init(model: OfficeModel, person: Person?, tab: Int = 0, trial: Result<[OfficeModel.Trial], JevError>? = nil, height: CGFloat = 620) {
        self.height = height
        _trial = State(initialValue: trial)
        self.model = model
        isNew = person == nil
        let p = person ?? Person(name: "", category: "", look: Self.randomLook())
        _draft = State(initialValue: p)
        _custom = State(initialValue: !p.category.isEmpty && !Preset.all.contains { $0.id == p.category })
        _tab = State(initialValue: tab)
    }

    private var invalid: OfficeModel.Invalid? { model.validate(draft) }

    var body: some View {
        HStack(spacing: 0) {
            preview
            VStack(spacing: 0) {
                if !draft.isManager {
                    HStack(spacing: 8) {
                        ForEach([(0, "Their mail", "envelope.fill"), (1, "Their look", "paintpalette.fill")], id: \.0) { i, t, icon in
                            Button { tab = i } label: { Label(t, systemImage: icon) }.buttonStyle(PaperButton(prominent: tab == i))
                                .accessibilityAddTraits(tab == i ? .isSelected : [])
                        }
                        Spacer()
                    }.padding(.horizontal, 24).padding(.top, 20)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) { if tab == 0 && !draft.isManager { mail } else { appearance } }
                        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
                footer
            }
        }
        .frame(width: 820, height: height).background(Color.panel).foregroundStyle(Color.paper)
        .environment(\.colorScheme, .dark)
        .confirmationDialog("Remove \(draft.name)?", isPresented: $confirmRemove) {
            Button("Remove \(draft.name)", role: .destructive) { let p = draft; dismiss(); model.remove(p) }
        } message: {
            let n = model.mail(for: draft.id).count
            Text(n == 0 ? "They have no mail." : "Their \(n) \(n == 1 ? "email goes" : "emails go") to \(model.manager.name). Nothing is deleted.")
        }
    }

    private var preview: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: PersonRenderer.image(draft.look, .frontA)).resizable().scaledToFit().frame(height: 290)
                .background(alignment: .bottom) { Ellipse().fill(Color.ink.opacity(0.45)).frame(width: 150, height: 26).offset(y: 6) }
                .accessibilityLabel("Preview: \(draft.look.hair.rawValue) hair, \(draft.look.outfit.rawValue), \(draft.look.accessory == .none ? "no accessory" : draft.look.accessory.rawValue)")
            Text(draft.name.isEmpty ? "Unnamed" : draft.name).font(.title(20)).lineLimit(1)
            Text(draft.category.isEmpty ? "No mail chosen yet" : draft.category).font(.system(size: 13)).foregroundStyle(Color(0xF3D5D0)).lineLimit(2).multilineTextAlignment(.center)
            Spacer()
            Button { draft.look = Self.randomLook() } label: { Label("Shuffle look", systemImage: "shuffle") }.buttonStyle(PaperButton())
        }
        .padding(20).frame(width: 260).frame(maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(0x9E1028), Color(0x4F0612)], startPoint: .topTrailing, endPoint: .bottomLeading))
    }

    private func label(_ s: String, _ hint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s).font(.system(size: 13, weight: .semibold))
            if let hint { Text(hint).font(.system(size: 12)).foregroundStyle(Color.soft) }
        }
    }
    private func field(_ title: String, _ prompt: String, _ text: Binding<String>, lines: ClosedRange<Int> = 1...1) -> some View {
        TextField(title, text: text, prompt: Text(prompt).foregroundStyle(Color.soft.opacity(0.75)), axis: lines.upperBound > 1 ? .vertical : .horizontal)
            .textFieldStyle(.plain).font(.system(size: 14)).lineLimit(lines).padding(10)
            .well(8)
    }
    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Name")
            field("Name", "For example, Nina", Binding(get: { draft.name }, set: { draft.name = String($0.prefix(24)) }))
        }
    }

    @ViewBuilder private var mail: some View {
        nameField
        VStack(alignment: .leading, spacing: 8) {
            label("What mail do they handle?")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Preset.all) { p in
                    let on = !custom && draft.category == p.id
                    let owner = model.workers.first { $0.id != draft.id && $0.category == p.id }
                    choice(p.id, owner.map { "Handled by \($0.name)" }, on) { custom = false; draft.category = p.id; draft.details = p.details }
                        .disabled(owner != nil)
                }
            }
            choice("Something else", "Describe it in your own words", custom) {
                if !custom { custom = true; draft.category = ""; draft.details = "" }
            }
        }
        if custom {
            VStack(alignment: .leading, spacing: 6) { label("Short title"); field("Short title", "For example, School", Binding(get: { draft.category }, set: { draft.category = String($0.prefix(32)) })) }
        }
        if custom || !draft.category.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                label("Description", "Say it the way you would brief a new assistant.")
                field("Description", "For example, anything from my kid's school or teachers", $draft.details, lines: 2...4)
            }
            VStack(alignment: .leading, spacing: 6) { label("Also include (optional)"); field("Also include", "For example, mail from the after-school club", $draft.include, lines: 1...3) }
            VStack(alignment: .leading, spacing: 6) { label("Never include (optional)"); field("Never include", "For example, fundraising newsletters", $draft.exclude, lines: 1...3) }
            tryOut
        }
    }

    @ViewBuilder private var tryOut: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                label("Try it on recent mail", model.usesJev ? "Sends your 8 newest open emails to Jev. Saves nothing." : "Demo keyword match. Jev will sort differently.")
                Spacer()
                Button(trying == nil ? "Try" : "Trying…") {
                    trial = nil
                    trying = Task { let r = await model.trial(draft); if !Task.isCancelled { trial = r; trying = nil } }
                }.buttonStyle(PaperButton()).disabled(invalid != nil || trying != nil || model.letters.isEmpty).accessibilityLabel("Try on recent mail")
            }
            switch trial {
            case .none: EmptyView()
            case .failure(let e): Label(e.message, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger)
            case .success(let rows):
                let n = rows.filter { $0.person?.id == draft.id }.count
                Text(n == 0 ? "None of these would come to \(draft.name)." : "\(n) of \(rows.count) would come to \(draft.name).").font(.system(size: 13, weight: .semibold))
                ForEach(rows) { t in
                    let mine = t.person?.id == draft.id
                    HStack(spacing: 8) {
                        Image(systemName: mine ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                        Text(t.message.subject).lineLimit(1)
                        Spacer()
                        Text(t.person.map { $0.id == draft.id ? draft.name : $0.name } ?? "Unsure, \(model.manager.name)").foregroundStyle(mine ? Color.paper : .soft)
                    }.font(.system(size: 13, weight: mine ? .semibold : .regular)).foregroundStyle(mine ? Color.paper : .soft)
                }
            }
        }
        .padding(14).well()
        .onChange(of: draft) { trial = nil; trying?.cancel(); trying = nil }
        .onDisappear { trying?.cancel(); trying = nil }
    }

    private func choice(_ title: String, _ sub: String?, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                if let sub { Text(sub).font(.system(size: 11)).foregroundStyle(on ? Color(0x5A2A34) : Color.soft).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 4)
            .foregroundStyle(on ? Color(Palette.black) : .paper)
            .background(on ? Color.paper : .well, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.ink, lineWidth: on ? 2 : 1.5))
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.ink).offset(y: on ? 3 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var appearance: some View {
        if draft.isManager { nameField }
        swatches("Skin", Self.skins, $draft.look.skin)
        parts("Hair", Look.Hair.allCases, $draft.look.hair) { l, v in var l = l; l.hair = v; return l }
        swatches("Hair color", Self.hairs, $draft.look.hairColor)
        parts("Outfit", Look.Outfit.allCases, $draft.look.outfit) { l, v in var l = l; l.outfit = v; return l }
        swatches("Accent color", Self.accents, $draft.look.accent)
        parts("Accessory", Look.Accessory.allCases, $draft.look.accessory) { l, v in var l = l; l.accessory = v; return l }
    }

    private func swatches(_ title: String, _ all: [UInt32], _ value: Binding<UInt32>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(title)
            HStack(spacing: 10) {
                ForEach(Array(all.enumerated()), id: \.offset) { i, c in
                    Button { value.wrappedValue = c } label: {
                        Circle().fill(Color(c)).frame(width: 28, height: 28).padding(4)
                            .overlay(Circle().inset(by: 4).strokeBorder(Color.ink, lineWidth: 2)).overlay(Circle().strokeBorder(value.wrappedValue == c ? Color.paper : .clear, lineWidth: 2.5))
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(title) \(i + 1) of \(all.count)")
                    .accessibilityAddTraits(value.wrappedValue == c ? .isSelected : [])
                }
            }
        }
    }
    private func parts<T: Hashable & RawRepresentable>(_ title: String, _ all: [T], _ value: Binding<T>, _ make: @escaping (Look, T) -> Look) -> some View where T.RawValue == String {
        VStack(alignment: .leading, spacing: 8) {
            label(title)
            HStack(spacing: 8) {
                ForEach(all, id: \.self) { v in
                    let on = value.wrappedValue == v
                    Button { value.wrappedValue = v } label: {
                        VStack(spacing: 4) {
                            Portrait(look: make(draft.look, v), size: 58)
                            Text(v.rawValue.capitalized).font(.system(size: 11, weight: on ? .bold : .medium)).foregroundStyle(on ? Color.paper : .soft)
                        }
                        .padding(5).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.paper : .clear, lineWidth: 2)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if !isNew && !draft.isManager { Button("Remove…") { confirmRemove = true }.buttonStyle(PaperButton(danger: true)) }
            if tried, let invalid { Label(invalid.rawValue, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger) }
            Spacer()
            Button("Cancel") { dismiss() }.buttonStyle(PaperButton()).keyboardShortcut(.cancelAction)
            Button(isNew ? "Add to office" : "Save changes") {
                tried = true
                if invalid != nil { tab = 0 } else if model.save(draft) { dismiss() }
            }.buttonStyle(PaperButton(prominent: true)).keyboardShortcut(.defaultAction)
        }
        .padding(16).background(Color(0x2A0710)).overlay(alignment: .top) { Rectangle().fill(Color.ink).frame(height: 2) }
    }
}

/// The system generator, or a repeatable one when a seed is given.
struct AnyRandom: RandomNumberGenerator {
    private var state: UInt64?
    init(_ seed: UInt64?) { state = seed }
    mutating func next() -> UInt64 {
        guard var x = state else { var sys = SystemRandomNumberGenerator(); return sys.next() }
        // SplitMix64
        x &+= 0x9E3779B97F4A7C15; state = x
        var z = x; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
