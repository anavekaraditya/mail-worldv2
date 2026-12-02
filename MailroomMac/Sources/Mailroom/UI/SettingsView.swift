import SwiftUI
import MailroomCore

struct SettingsView: View {
    @ObservedObject var model: OfficeModel
    var app: AppSession? = nil
    var startWithError: String? = nil
    @State private var key = ""
    @State private var checking = false
    @State private var error: String?
    @State private var confirmRemove = false
    @State private var draft = Thresholds()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Settings").font(.title(18)); Spacer() }.padding(24)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) { if let app { GmailSettings(app: app) }; mac; jev; SummarySettings(model: model, app: app); if model.usesJev || model.sortIssue?.badKey == true { certainty; usage } }
                    .padding(.horizontal, 24).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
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

    private func small(_ s: String) -> some View { Text(s).font(.system(size: 13)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }

    @AppStorage("menuBar") private var menuBar = true
    private var mac: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("On your Mac").font(.title(15))
            Toggle("Show new mail in the menu bar", isOn: $menuBar).toggleStyle(.switch).font(.system(size: 13))
            small("The Dock icon shows how many emails are new. When Mailroom is in the background, new Gmail sends one notification per person.")
        }
    }

    @ViewBuilder private var jev: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sorting with Jev").font(.title(15))
            if model.usesJev && model.sortIssue?.badKey != true {
                Label("Connected. Your key is in Keychain.", systemImage: "checkmark.circle.fill").font(.system(size: 13))
                HStack {
                    Button("Sort everything again") { Task { await model.resortUnsorted(all: true) }; dismiss() }.buttonStyle(PaperButton()).disabled(model.sorting || model.letters.isEmpty)
                    Button("Remove key…") { confirmRemove = true }.buttonStyle(PaperButton(danger: true))
                }
                small("Sorting again sends every email in the office to TypeSafe, except the ones you placed yourself.")
            } else {
                small(model.isDemo ? "Without Jev, the demo sorts by matching keywords." : "New mail is saved and waits until Jev is connected. Once connected, new mail is sent to TypeSafe as it arrives. Mail from before you connected Gmail waits for your OK.")
                SecureField("TypeSafe key", text: $key, prompt: Text("TypeSafe key").foregroundStyle(Color.soft.opacity(0.8)))
                    .textFieldStyle(.plain).font(.system(size: 14)).padding(10)
                    .well(8)
                    .onSubmit(connect)
                if let error { Label(error, systemImage: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(Color.danger) }
                HStack(spacing: 12) {
                    Button(checking ? "Checking…" : "Connect Jev", action: connect).buttonStyle(PaperButton(prominent: true)).disabled(key.isEmpty || checking)
                    Link("Get a key", destination: URL(string: "https://console.typesafe.ai/keys")!).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("What leaves your Mac").font(.system(size: 13, weight: .semibold))
                small("For each email: sender, recipient, subject, date, whether it has an unsubscribe link, and the first 2,000 characters. Your people's mail descriptions go with it.")
                small("TypeSafe says Jev is not trained on requests. How long they keep them is covered by their data agreement.")
                Link("Read TypeSafe's legal page", destination: URL(string: "https://docs.typesafe.ai/legal")!).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.paper)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading).well()
        }
    }

    private func connect() {
        guard !key.isEmpty, !checking else { return }
        checking = true; error = nil
        Task { error = await model.connectJev(key); checking = false; if error == nil { key = ""; await model.sortWaiting() } }
    }

    private var certainty: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How sure Jev must be").font(.title(15))
            slider("Choosing the person", $draft.confidence)
            slider("Fitting anyone at all", $draft.fitsAny)
            small("Below these, mail goes to \(model.manager.name). Changes apply to sorted mail right away and send nothing.")
        }
    }
    private func slider(_ title: String, _ v: Binding<Double>) -> some View {
        HStack {
            Text(title).font(.system(size: 13)).frame(width: 150, alignment: .leading)
            Slider(value: v, in: 0.3...0.99, step: 0.01) { editing in if !editing { model.setThresholds(draft) } }.tint(Color.paper).accessibilityLabel(title)
            Text("\(Int((v.wrappedValue * 100).rounded()))%").font(.system(size: 13).monospacedDigit()).frame(width: 42, alignment: .trailing)
        }
    }
    private var usage: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Usage").font(.title(15))
            small("\(model.tokens.formatted()) input tokens, about \(model.costEstimate.formatted(.currency(code: "USD").precision(.fractionLength(4)))) at the published price. Your TypeSafe console has the real bill.")
        }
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
