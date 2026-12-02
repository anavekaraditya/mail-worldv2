import SwiftUI
import MailroomCore

struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general = "General", gmail = "Gmail", sorting = "Sorting", summaries = "Summaries"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .gmail: return "envelope"
            case .sorting: return "arrow.triangle.branch"
            case .summaries: return "text.alignleft"
            }
        }
    }
    @ObservedObject var model: OfficeModel
    var app: AppSession? = nil
    var startWithError: String? = nil
    @State private var tab: Tab
    @State private var key = ""
    @State private var checking = false
    @State private var error: String?
    @State private var confirmRemove = false
    @State private var draft = Thresholds()
    @Environment(\.dismiss) private var dismiss

    /// Opens on `tab`, or on Sorting when there is a key problem to show.
    init(model: OfficeModel, app: AppSession? = nil, startWithError: String? = nil, tab: Tab? = nil) {
        self.model = model; self.app = app; self.startWithError = startWithError
        _tab = State(initialValue: tab ?? (startWithError != nil || model.sortIssue?.badKey == true ? .sorting : .general))
    }
    private var tabs: [Tab] { app == nil ? Tab.allCases.filter { $0 != .gmail } : Tab.allCases }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Text("Settings").font(.title(15))
                HStack(spacing: 4) { ForEach(tabs) { t in tabButton(t) } }
            }
            .padding(.top, 16).padding(.bottom, 12).frame(maxWidth: .infinity)
            Rectangle().fill(Color.ink).frame(height: 2)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch tab {
                    case .general: general
                    case .gmail: if let app { GmailSettings(app: app) }
                    case .sorting: jev
                    case .summaries: SummarySettings(model: model, app: app)
                    }
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button("Done") { key = ""; dismiss() }.buttonStyle(PaperButton(prominent: true)).keyboardShortcut(.cancelAction) }
                .padding(16).background(Color(0x2A0710)).overlay(alignment: .top) { Rectangle().fill(Color.ink).frame(height: 2) }
        }
        .frame(width: 560, height: 620).background(Color.panel).foregroundStyle(Color.paper).environment(\.colorScheme, .dark)
        .onAppear { draft = model.thresholds; error = startWithError }
        .onDisappear { key = "" }
        .confirmationDialog("Remove your Jev key?", isPresented: $confirmRemove) {
            Button("Remove key", role: .destructive) { model.disconnectJev() }
        } message: { Text("It is deleted from Keychain. Mail that is already sorted stays where it is.") }
    }

    private func tabButton(_ t: Tab) -> some View {
        Button { tab = t } label: {
            VStack(spacing: 4) {
                Image(systemName: t.icon).font(.system(size: 15, weight: .semibold)).frame(height: 18)
                Text(t.rawValue).font(.system(size: 11, weight: .semibold))
            }
            .frame(width: 84, height: 50)
            .foregroundStyle(tab == t ? Color.paper : Color.soft)
            .background(tab == t ? Color.raised : .clear, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tab == t ? Color.ink : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(tab == t ? .isSelected : [])
    }

    // MARK: General
    @AppStorage("menuBar") private var menuBar = true
    private var general: some View {
        SettingsGroup(title: "Menu bar and Dock", footer: "The Dock icon shows how many emails are new. When Mailroom is in the background, new Gmail sends one notification per person.") {
            SettingsRow(title: "Show new mail in the menu bar") {
                Toggle("Show new mail in the menu bar", isOn: $menuBar).toggleStyle(.switch).labelsHidden().controlSize(.small)
            }
        }
    }

    // MARK: Sorting
    private var connected: Bool { model.usesJev && model.sortIssue?.badKey != true }
    @ViewBuilder private var jev: some View {
        SettingsGroup(title: "Jev by TypeSafe") {
            if connected {
                SettingsRow(title: "Connected", detail: "New mail is sorted as it arrives. Your key is in Keychain.", icon: "checkmark.circle.fill", tint: .newMail) {
                    Button("Remove…") { confirmRemove = true }.buttonStyle(PaperButton(danger: true, compact: true))
                }
                RowDivider()
                SettingsRow(title: "Sort everything again", detail: "Sends every email in the office to TypeSafe, except the ones you placed yourself.") {
                    Button("Sort again") { Task { await model.resortUnsorted(all: true) }; dismiss() }
                        .buttonStyle(PaperButton(compact: true)).disabled(model.sorting || model.letters.isEmpty)
                }
            } else {
                SettingsBlock {
                    Text(model.isDemo ? "Without Jev, the demo sorts by matching keywords." : "New mail is saved and waits until Jev is connected. Mail from before you connected Gmail waits for your OK.")
                        .font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                    KeyField(prompt: "TypeSafe key", text: $key, action: "Connect", busy: checking, submit: connect)
                    if let error { ErrorLine(text: error) }
                    Link("Get a key from TypeSafe", destination: URL(string: "https://console.typesafe.ai/keys")!).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.paper)
                }
            }
        }
        if model.usesJev || model.sortIssue?.badKey == true {
            SettingsGroup(title: "How sure Jev must be", footer: "Below these, mail goes to \(model.manager.name). Changes apply to sorted mail right away and send nothing.") {
                slider("Choosing the person", $draft.confidence)
                RowDivider()
                slider("Fitting anyone at all", $draft.fitsAny)
            }
            SettingsGroup(title: "Usage") {
                SettingsRow(title: "\(model.tokens.formatted()) input tokens", detail: "About \(model.costEstimate.formatted(.currency(code: "USD").precision(.fractionLength(4)))) at the published price. Your TypeSafe console has the real bill.", icon: "chart.bar")
            }
        }
        PrivacyNote(lines: [
            "For each email: sender, recipient, subject, date, whether it has an unsubscribe link, and the first 2,000 characters. Your people's mail descriptions go with it.",
            "TypeSafe says Jev is not trained on requests. How long they keep them is covered by their data agreement."
        ], link: ("Read TypeSafe's legal page", URL(string: "https://docs.typesafe.ai/legal")!))
    }

    private func connect() {
        guard !key.isEmpty, !checking else { return }
        checking = true; error = nil
        Task { error = await model.connectJev(key); checking = false; if error == nil { key = ""; await model.sortWaiting() } }
    }

    private func slider(_ title: String, _ v: Binding<Double>) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13, weight: .semibold)).frame(width: 150, alignment: .leading)
            Slider(value: v, in: 0.3...0.99, step: 0.01) { editing in if !editing { model.setThresholds(draft) } }.tint(Color.paper).controlSize(.small).accessibilityLabel(title)
            Text("\(Int((v.wrappedValue * 100).rounded()))%").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(Color.soft).frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}

/// Stays until sorting works again, because mail is waiting behind it.
struct IssueBar: View {
    @ObservedObject var model: OfficeModel
    let issue: SortIssue
    var settings: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.danger).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(issue.text).font(.system(size: 13, weight: .semibold))
                Text(model.waiting == 0 ? "Everything stayed where it was." : "\(model.waiting) \(model.waiting == 1 ? "email is" : "emails are") saved and waiting.").font(.system(size: 12)).foregroundStyle(Color.soft)
            }
            if issue.badKey { Button(model.usesJev ? "Fix key" : "Connect Jev", action: settings).buttonStyle(PaperButton(prominent: true)) }
            else if model.waiting > 0 { Button("Try again") { Task { await model.sortWaiting() } }.buttonStyle(PaperButton(prominent: true)).disabled(model.sorting) }
            if model.waiting > 0 { Button("Give to \(model.manager.name)") { model.giveWaitingToManager() }.buttonStyle(PaperButton()) }
            else if !issue.badKey { Button { model.dismissIssue() } label: { Image(systemName: "xmark") }.buttonStyle(IconButton()).accessibilityLabel("Dismiss") }
        }
        .padding(12).foregroundStyle(Color.paper).inked(12)
        .accessibilityElement(children: .contain)
    }
}
